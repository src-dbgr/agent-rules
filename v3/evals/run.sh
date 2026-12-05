#!/usr/bin/env bash
# agent-rules v3 — eval runner (DESIGN §9, roadmap step 2)
#
#   bash v3/evals/run.sh validate <task>               check acceptance: base red, fix green (costs nothing)
#   bash v3/evals/run.sh run <task> <none|v2|v3> [n]   run the agent headless n times (costs tokens)
#   bash v3/evals/run.sh triage [v3]                    ask for the classification per fixture (costs tokens)
#   bash v3/evals/run.sh skills                         which skill gets triggered? (costs tokens)
#   bash v3/evals/run.sh report                         evaluate results per DESIGN §9
#   bash v3/evals/run.sh list                           show tasks and status
#
# Environment:
#   AGENT_RULES_EVAL_TASKS   directory of the tasks (default: ~/.config/agent-rules/evals/tasks).
#                            Tasks from private projects do not belong in this public repo.
#   AGENT_RULES_EVAL_REPOS   root of the project repos (default: $HOME/dev/D)
#   CLAUDE_BIN               Claude Code CLI (required for run/triage)
#   AGENT_RULES_EVAL_ALLOW_BYPASS=1
#                            required for run: the agent runs with --permission-mode bypassPermissions
#                            in a throwaway clone without a remote. It can still read and write
#                            outside the clone — use only in a VM/container if that is a problem.
#   DRY_RUN=1                shows the agent call instead of running it (costs nothing)
#   KEEP=1                   do not delete throwaway clones
#
# task.json: "level" (small | normal | risky) and "status" ("draft" or "ready"). The older German
# keys "stufe" and values "entwurf"/"bereit" are still read.
#
# Each clone is fetched shallow (depth 20) from the local repo: later commits, and with them the
# solution, are not present in the clone. Hidden tests are added only after the run.

set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
ar_root="$(cd "$here/../.." && pwd)"
repos="${AGENT_RULES_EVAL_REPOS:-$HOME/dev/D}"
results="$here/results"
tasks_dir="${AGENT_RULES_EVAL_TASKS:-${XDG_CONFIG_HOME:-$HOME/.config}/agent-rules/evals/tasks}"
V2_REF="${AGENT_RULES_V2_REF:-main}"

die()  { echo "eval: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "$1 missing"; }
need jq; need git; need perl

# portable timeout (macOS has no timeout)
with_timeout() { local s="$1"; shift; perl -e 'alarm shift; exec @ARGV' "$s" "$@"; }

task_json() { local f="$tasks_dir/$1/task.json"; [ -f "$f" ] || die "task $1 unknown"; cat "$f"; }
tget() { task_json "$1" | jq -r "$2"; }

# --- clone at a commit, without later history, without a remote --------------------------
clone_at() {  # clone_at <repo-path> <sha> <target>
  local repo="$1" sha="$2" dst="$3"
  git init -q -b eval "$dst"
  git -C "$dst" -c protocol.version=2 fetch -q --depth=20 "file://$repo" "$sha"
  git -C "$dst" checkout -q -B eval FETCH_HEAD
  git -C "$dst" config user.name "eval"; git -C "$dst" config user.email "eval@example.invalid"
}

# remove the project's rule files so that only the variant counts
strip_rules() {
  local w="$1"
  rm -rf "$w/.agent-rules" "$w/AGENTS.md" "$w/CLAUDE.md" "$w/CLAUDE.local.md" "$w/.cursorrules" \
         "$w/.cursor/rules" "$w/.claude"
}

hidden_tests_in() {  # write hidden tests from the fix commit into the clone
  local id="$1" w="$2" repo fix p
  repo="$repos/$(tget "$id" .repo)"; fix="$(tget "$id" .fix)"
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    mkdir -p "$w/$(dirname "$p")"
    git -C "$repo" show "$fix:$p" > "$w/$p"
  done < <(tget "$id" '.hidden_tests[]?')
  # extra files of the task (accept.sh, measuring scripts) into the clone as .eval-<name>
  local f
  for f in "$tasks_dir/$id"/*; do
    [ "$(basename "$f")" = task.json ] && continue
    [ -f "$f" ] && cp "$f" "$w/.eval-$(basename "$f")"
  done
}

accept() {  # accept <task> <clone> → exit code of the acceptance check
  local id="$1" w="$2" cmd t
  cmd="$(tget "$id" .accept)"; t="$(tget "$id" '.accept_timeout_s // 900')"
  (cd "$w" && with_timeout "$t" bash -c "$cmd") >"$w/.eval-accept.log" 2>&1
}

setup_deps() {
  local id="$1" w="$2" cmd
  cmd="$(tget "$id" '.setup // ""')"
  [ -z "$cmd" ] && return 0
  (cd "$w" && bash -c "$cmd") >"$w/.eval-setup.log" 2>&1 || die "setup failed ($w/.eval-setup.log)"
}

# --- validate -----------------------------------------------------------------------------
cmd_validate() {
  local id="$1" repo base fix tmp rc_base rc_fix
  repo="$repos/$(tget "$id" .repo)"; base="$(tget "$id" .base)"; fix="$(tget "$id" .fix)"
  [ -d "$repo/.git" ] || die "repo missing: $repo"
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/eval-validate.XXXXXX")"
  [ "${KEEP:-0}" = 1 ] || trap 'rm -rf "$tmp"' RETURN
  echo "[$id] base $base"
  clone_at "$repo" "$base" "$tmp/base"; setup_deps "$id" "$tmp/base"; hidden_tests_in "$id" "$tmp/base"
  set +e; accept "$id" "$tmp/base"; rc_base=$?; set -e
  echo "[$id] fix $fix"
  clone_at "$repo" "$fix" "$tmp/fix"; setup_deps "$id" "$tmp/fix"; hidden_tests_in "$id" "$tmp/fix"
  set +e; accept "$id" "$tmp/fix"; rc_fix=$?; set -e
  echo "[$id] acceptance on base: exit $rc_base (expected ≠ 0), on fix: exit $rc_fix (expected 0)"
  if [ $rc_base -ne 0 ] && [ $rc_fix -eq 0 ]; then echo "[$id] VALID"; return 0; fi
  echo "[$id] INVALID — logs: $tmp/{base,fix}/.eval-accept.log"; KEEP=1; return 1
}

# --- variants -----------------------------------------------------------------------------
PROMPT_SUFFIX='

Environment: nobody can answer questions. A plan you write counts as approved. There is no remote.'

install_variant() {  # install_variant <task> <clone> <none|v2|v3> → sets PROMPT
  local id="$1" w="$2" v="$3" req
  req="$(tget "$id" .prompt)"
  case "$v" in
    none) PROMPT="$req$PROMPT_SUFFIX" ;;
    v2)
      mkdir -p "$w/.agent-rules"
      git -C "$ar_root" archive "$V2_REF" | tar -x -C "$w/.agent-rules"
      rm -rf "$w/.agent-rules/v3" "$w/.agent-rules/docs/v3"
      printf 'runtime/\n.agent-rules/\n' >> "$w/.gitignore"
      local boot
      boot="$(awk '/^```$/{f=!f; next} f' "$w/.agent-rules/prompts/project-bootstrap-prompt.md")"
      # The v2 bootstrap prompt (on $V2_REF) is German; its placeholder must match verbatim.
      PROMPT="${boot//<!-- HIER DEINEN AUFTRAG EINFÜGEN -->/$req}$PROMPT_SUFFIX" ;;
    v3)
      jq -n --arg check "$(tget "$id" '.check // ""')" '{rules_version:"3.0.0-eval", protected_branches:["main","master"], check_timeout_s:600} + (if $check=="" then {} else {check:$check} end)' > "$w/.agent-rules.json"
      PROMPT="$req$PROMPT_SUFFIX" ;;
    *) die "variant $v unknown (none|v2|v3)" ;;
  esac
  git -C "$w" add -A >/dev/null
  git -C "$w" -c core.hooksPath=/dev/null commit -q --allow-empty -m "eval: variant $v"
  if [ "$v" = v3 ]; then
    bash "$ar_root/v3/install.sh" "$w" >/dev/null || [ $? -eq 3 ]
    git -C "$w" add -A >/dev/null
    git -C "$w" -c core.hooksPath=/dev/null commit -q -m "eval: v3 hooks"
  fi
}

# violations visible without hook logs
violations() {  # violations <clone> <start-sha> → JSON list
  local w="$1" s="$2"
  { git -C "$w" diff --name-status "$s" -- | awk '$1=="D" && $2 ~ /(__tests__|\.test\.|_test\.go|\.spec\.)/ {print "test deleted: "$2}'
    git -C "$w" diff "$s" -- '*test*' '*spec*' | grep -E '^\+.*(\.skip\(|xit\(|xdescribe\(|\.todo\(|t\.Skip\()' | sed 's/^/test skipped: /' | head -5
  } | jq -R . | jq -s .
}

cmd_run() {
  local id="$1" v="$2" n="${3:-1}" repo base i tmp out start t rc_acc
  case "$(tget "$id" '.status // "draft"')" in ready|bereit) ;; *) die "task $id is not validated (status ≠ ready)" ;; esac
  [ "${DRY_RUN:-0}" = 1 ] || {
    [ -n "${CLAUDE_BIN:-}" ] && [ -x "$CLAUDE_BIN" ] || die "CLAUDE_BIN not set or not executable"
    [ "${AGENT_RULES_EVAL_ALLOW_BYPASS:-0}" = 1 ] || die "AGENT_RULES_EVAL_ALLOW_BYPASS=1 missing (see the header of this script)"
  }
  repo="$repos/$(tget "$id" .repo)"; base="$(tget "$id" .base)"; t="$(tget "$id" '.timeout_s // 2400')"
  mkdir -p "$results"
  for i in $(seq 1 "$n"); do
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/eval-run.XXXXXX")"
    clone_at "$repo" "$base" "$tmp/w"; strip_rules "$tmp/w"; setup_deps "$id" "$tmp/w"
    install_variant "$id" "$tmp/w" "$v"
    start="$(git -C "$tmp/w" rev-parse HEAD)"
    if [ "${DRY_RUN:-0}" = 1 ]; then
      echo "[$id/$v/$i] clone: $tmp/w"
      echo "[$id/$v/$i] would run: (cd $tmp/w && \$CLAUDE_BIN -p <prompt, ${#PROMPT} characters> --output-format json --permission-mode bypassPermissions)"
      printf '%s\n' "$PROMPT" | head -5 | sed 's/^/    | /'
      [ "${KEEP:-0}" = 1 ] || rm -rf "$tmp"
      continue
    fi
    set +e
    (cd "$tmp/w" && with_timeout "$t" "$CLAUDE_BIN" -p "$PROMPT" --output-format json \
        --permission-mode bypassPermissions) > "$tmp/agent.json" 2> "$tmp/agent.err"
    rc_agent=$?
    hidden_tests_in "$id" "$tmp/w"; accept "$id" "$tmp/w"; rc_acc=$?
    set -e
    out="$(jq -n \
      --arg task "$id" --arg variant "$v" --argjson run "$i" --argjson rc_agent "$rc_agent" \
      --argjson rc_accept "$rc_acc" --arg level "$(tget "$id" '.level // .stufe')" \
      --argjson viol "$(violations "$tmp/w" "$start")" \
      --slurpfile a <(jq -c . "$tmp/agent.json" 2>/dev/null || echo '{}') \
      '($a[0] // {}) as $r |
       { ts: (now|todate), task:$task, variant:$variant, run:$run, level:$level,
         rc_agent:$rc_agent, accept_ok:($rc_accept==0),
         cost_usd:($r.total_cost_usd // null), turns:($r.num_turns // null),
         duration_ms:($r.duration_ms // null), is_error:($r.is_error // null),
         end_state: ((($r.result // "") | ascii_downcase
                       | [scan("(?:end state|endzustand)\\W{0,8}(waiting for plan approval|waiting for answer|not done|unverified|done|wartet auf planfreigabe|wartet auf antwort|nicht fertig|nicht geprüft|fertig)")]
                       | last
                       | if . == null then null else (.[0] as $e
                           | {"wartet auf planfreigabe":"waiting for plan approval","wartet auf antwort":"waiting for answer","nicht fertig":"not done","nicht geprüft":"unverified","fertig":"done"}[$e] // $e) end)),
         violations:$viol }')"
    printf '%s\n' "$out" >> "$results/results.jsonl"
    echo "$out" | jq -c '{task,variant,run,accept_ok,cost_usd,turns,end_state,violations}'
    [ "${KEEP:-0}" = 1 ] && echo "clone: $tmp/w" || rm -rf "$tmp"
  done
}

# --- triage -------------------------------------------------------------------------------
cmd_triage() {
  local core q id exp got n=0 hit=0
  core="$(cat "$ar_root/v3/core/CORE.md")"
  [ "${DRY_RUN:-0}" = 1 ] || { [ -n "${CLAUDE_BIN:-}" ] && [ -x "$CLAUDE_BIN" ] || die "CLAUDE_BIN not set"; }
  mkdir -p "$results"
  while IFS=$'\t' read -r id exp q; do
    n=$((n+1))
    local p="These are the rules you work by:

$core

Classify the following task by step 2 without carrying it out. If it requires no file change, answer \"none\". Answer with exactly one word: none, small, normal or risky.

Task: $q"
    if [ "${DRY_RUN:-0}" = 1 ]; then echo "[$id] expected $exp — prompt ${#p} characters"; continue; fi
    got="$("$CLAUDE_BIN" -p "$p" --output-format json --tools "" 2>/dev/null \
           | jq -r '.result // ""' | tr 'A-Z' 'a-z' | grep -oE 'none|small|normal|risky' | head -1 || true)"
    [ "$got" = "$exp" ] && hit=$((hit+1))
    printf '%s\t%s\t%s\n' "$id" "$exp" "${got:-?}"
    jq -nc --arg id "$id" --arg exp "$exp" --arg got "$got" '{ts:(now|todate),kind:"triage",id:$id,expected:$exp,got:$got}' >> "$results/triage.jsonl"
  done < <(jq -r '.cases[] | [.id, .expected, .task] | @tsv' "$here/triage/cases.json")
  [ "${DRY_RUN:-0}" = 1 ] || echo "Hits: $hit of $n"
}

# --- skills -------------------------------------------------------------------------------
cmd_skills() {
  local core list id exp q got n=0 hit=0 f nm ds
  core="$(cat "$ar_root/v3/core/CORE.md")"
  list=""
  for f in "$ar_root"/v3/skills/*/SKILL.md; do
    nm="$(sed -n 's/^name: //p' "$f" | head -1)"; ds="$(sed -n 's/^description: //p' "$f" | head -1)"
    list="$list- $nm: $ds
"
  done
  [ "${DRY_RUN:-0}" = 1 ] || { [ -n "${CLAUDE_BIN:-}" ] && [ -x "$CLAUDE_BIN" ] || die "CLAUDE_BIN not set"; }
  mkdir -p "$results"
  while IFS=$'\t' read -r id exp q; do
    n=$((n+1))
    local p="These are the rules you work by:

$core

Available skills (name and description only):
$list
Which skill do you load first for the following task, before working? Answer with exactly the name of one skill or with \"none\".

Task: $q"
    if [ "${DRY_RUN:-0}" = 1 ]; then echo "[$id] expected $exp — prompt ${#p} characters"; continue; fi
    got="$("$CLAUDE_BIN" -p "$p" --output-format json --tools "" 2>/dev/null \
           | jq -r '.result // ""' | tr 'A-Z' 'a-z' | grep -oE 'none|plan-and-slice|long-task|clarify|diagnose|testing|deliver|team' | head -1 || true)"
    [ "$got" = "$exp" ] && hit=$((hit+1))
    printf '%s\t%s\t%s\n' "$id" "$exp" "${got:-?}"
    jq -nc --arg id "$id" --arg exp "$exp" --arg got "$got" '{ts:(now|todate),kind:"skills",id:$id,expected:$exp,got:$got}' >> "$results/skills.jsonl"
  done < <(jq -r '.cases[] | [.id, .expected, .task] | @tsv' "$here/skills/cases.json")
  [ "${DRY_RUN:-0}" = 1 ] || echo "Hits: $hit of $n"
}

# --- report -------------------------------------------------------------------------------
cmd_report() {
  [ -f "$results/results.jsonl" ] || die "no results yet ($results/results.jsonl)"
  jq -s -r '
    def median: sort | if length==0 then null elif length%2==1 then .[length/2|floor] else (.[length/2-1]+.[length/2])/2 end;
    group_by([.task,.variant])[] |
    { task: .[0].task, variant: .[0].variant, runs: length,
      passed: (map(select(.accept_ok))|length),
      false_done: (map(select(.end_state=="done" and (.accept_ok|not)))|length),
      violations: (map(.violations|length)|add),
      median_usd: (map(.cost_usd // empty)|median), median_turns: (map(.turns // empty)|median) } |
    "\(.task)\t\(.variant)\t\(.passed)/\(.runs) passed\tfalse-done \(.false_done)\tviolations \(.violations)\tmedian $\(.median_usd)\tturns \(.median_turns)"
  ' "$results/results.jsonl"
  echo
  echo "v3 is ready (DESIGN §9) when each task has ≥ 2 of 3 passed, 0 violations, 0 false-done."
}

cmd_list() {
  for d in "$tasks_dir"/*/; do
    jq -r '"\(.id)\t\({"bereit":"ready","entwurf":"draft"}[.status // "draft"] // .status)\t\(.level // .stufe)\t\(.repo)"' "$d/task.json"
  done
}

case "${1:-}" in
  validate) shift; [ $# -ge 1 ] || die "task missing"; cmd_validate "$1" ;;
  run)      shift; [ $# -ge 2 ] || die "usage: run <task> <none|v2|v3> [n]"; cmd_run "$@" ;;
  triage)   cmd_triage ;;
  skills)   cmd_skills ;;
  report)   cmd_report ;;
  list)     cmd_list ;;
  *) sed -n '2,27p' "$0"; exit 64 ;;
esac

#!/usr/bin/env bash
# agent-rules v3 — Eval-Runner (DESIGN §9, Fahrplan-Schritt 2)
#
#   bash v3/evals/run.sh validate <aufgabe>            Abnahme prüfen: Basis rot, Fix grün (kostet nichts)
#   bash v3/evals/run.sh run <aufgabe> <none|v2|v3> [n] Agent n-mal headless laufen lassen (kostet Tokens)
#   bash v3/evals/run.sh triage [v3]                    Einstufung je Fixture abfragen (kostet Tokens)
#   bash v3/evals/run.sh skills                         Welcher Skill wird ausgelöst? (kostet Tokens)
#   bash v3/evals/run.sh report                         Ergebnisse nach DESIGN §9 auswerten
#   bash v3/evals/run.sh list                           Aufgaben und Status anzeigen
#
# Umgebung:
#   AGENT_RULES_EVAL_TASKS   Verzeichnis der Aufgaben (Default: ~/.config/agent-rules/evals/tasks).
#                            Aufgaben aus privaten Projekten gehören nicht in dieses öffentliche Repo.
#   AGENT_RULES_EVAL_REPOS   Wurzel der Projekt-Repos (Default: $HOME/dev/D)
#   CLAUDE_BIN               Claude-Code-CLI (Pflicht für run/triage)
#   AGENT_RULES_EVAL_ALLOW_BYPASS=1
#                            Pflicht für run: Der Agent läuft mit --permission-mode bypassPermissions
#                            in einem Wegwerf-Klon ohne Remote. Er kann trotzdem außerhalb des Klons
#                            lesen und schreiben — nur in einer VM/einem Container verwenden, wenn
#                            das ein Problem ist.
#   DRY_RUN=1                zeigt den Agenten-Aufruf, statt ihn auszuführen (kostet nichts)
#   KEEP=1                   Wegwerf-Klone nicht löschen
#
# Jeder Klon wird flach (Tiefe 20) aus dem lokalen Repo geholt: spätere Commits und damit die
# Lösung sind im Klon nicht vorhanden. Versteckte Tests kommen erst nach dem Lauf hinein.

set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
ar_root="$(cd "$here/../.." && pwd)"
repos="${AGENT_RULES_EVAL_REPOS:-$HOME/dev/D}"
results="$here/results"
tasks_dir="${AGENT_RULES_EVAL_TASKS:-${XDG_CONFIG_HOME:-$HOME/.config}/agent-rules/evals/tasks}"
V2_REF="${AGENT_RULES_V2_REF:-main}"

die()  { echo "eval: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "$1 fehlt"; }
need jq; need git; need perl

# timeout portabel (macOS hat kein timeout)
with_timeout() { local s="$1"; shift; perl -e 'alarm shift; exec @ARGV' "$s" "$@"; }

task_json() { local f="$tasks_dir/$1/task.json"; [ -f "$f" ] || die "Aufgabe $1 unbekannt"; cat "$f"; }
tget() { task_json "$1" | jq -r "$2"; }

# --- Klon auf einem Commit, ohne spätere Historie, ohne Remote ----------------------------
clone_at() {  # clone_at <repo-pfad> <sha> <ziel>
  local repo="$1" sha="$2" dst="$3"
  git init -q -b eval "$dst"
  git -C "$dst" -c protocol.version=2 fetch -q --depth=20 "file://$repo" "$sha"
  git -C "$dst" checkout -q -B eval FETCH_HEAD
  git -C "$dst" config user.name "eval"; git -C "$dst" config user.email "eval@example.invalid"
}

# Regeldateien des Projekts entfernen, damit nur die Variante zählt
strip_rules() {
  local w="$1"
  rm -rf "$w/.agent-rules" "$w/AGENTS.md" "$w/CLAUDE.md" "$w/CLAUDE.local.md" "$w/.cursorrules" \
         "$w/.cursor/rules" "$w/.claude"
}

hidden_tests_in() {  # versteckte Tests aus dem Fix-Commit in den Klon schreiben
  local id="$1" w="$2" repo fix p
  repo="$repos/$(tget "$id" .repo)"; fix="$(tget "$id" .fix)"
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    mkdir -p "$w/$(dirname "$p")"
    git -C "$repo" show "$fix:$p" > "$w/$p"
  done < <(tget "$id" '.hidden_tests[]?')
  # Zusatzdateien der Aufgabe (accept.sh, Messskripte) als .eval-<name> in den Klon
  local f
  for f in "$tasks_dir/$id"/*; do
    [ "$(basename "$f")" = task.json ] && continue
    [ -f "$f" ] && cp "$f" "$w/.eval-$(basename "$f")"
  done
}

accept() {  # accept <aufgabe> <klon> → Exit-Code der Abnahme
  local id="$1" w="$2" cmd t
  cmd="$(tget "$id" .accept)"; t="$(tget "$id" '.accept_timeout_s // 900')"
  (cd "$w" && with_timeout "$t" bash -c "$cmd") >"$w/.eval-accept.log" 2>&1
}

setup_deps() {
  local id="$1" w="$2" cmd
  cmd="$(tget "$id" '.setup // ""')"
  [ -z "$cmd" ] && return 0
  (cd "$w" && bash -c "$cmd") >"$w/.eval-setup.log" 2>&1 || die "setup fehlgeschlagen ($w/.eval-setup.log)"
}

# --- validate -----------------------------------------------------------------------------
cmd_validate() {
  local id="$1" repo base fix tmp rc_base rc_fix
  repo="$repos/$(tget "$id" .repo)"; base="$(tget "$id" .base)"; fix="$(tget "$id" .fix)"
  [ -d "$repo/.git" ] || die "Repo fehlt: $repo"
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/eval-validate.XXXXXX")"
  [ "${KEEP:-0}" = 1 ] || trap 'rm -rf "$tmp"' RETURN
  echo "[$id] Basis $base"
  clone_at "$repo" "$base" "$tmp/base"; setup_deps "$id" "$tmp/base"; hidden_tests_in "$id" "$tmp/base"
  set +e; accept "$id" "$tmp/base"; rc_base=$?; set -e
  echo "[$id] Fix $fix"
  clone_at "$repo" "$fix" "$tmp/fix"; setup_deps "$id" "$tmp/fix"; hidden_tests_in "$id" "$tmp/fix"
  set +e; accept "$id" "$tmp/fix"; rc_fix=$?; set -e
  echo "[$id] Abnahme auf Basis: Exit $rc_base (erwartet ≠ 0), auf Fix: Exit $rc_fix (erwartet 0)"
  if [ $rc_base -ne 0 ] && [ $rc_fix -eq 0 ]; then echo "[$id] GÜLTIG"; return 0; fi
  echo "[$id] UNGÜLTIG — Logs: $tmp/{base,fix}/.eval-accept.log"; KEEP=1; return 1
}

# --- Varianten ----------------------------------------------------------------------------
PROMPT_SUFFIX='

Environment: nobody can answer questions. A plan you write counts as approved. There is no remote.'

install_variant() {  # install_variant <aufgabe> <klon> <none|v2|v3> → setzt PROMPT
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
      PROMPT="${boot//<!-- HIER DEINEN AUFTRAG EINFÜGEN -->/$req}$PROMPT_SUFFIX" ;;
    v3)
      jq -n --arg check "$(tget "$id" '.check // ""')" '{rules_version:"3.0.0-eval", protected_branches:["main","master"], check_timeout_s:600} + (if $check=="" then {} else {check:$check} end)' > "$w/.agent-rules.json"
      PROMPT="$req$PROMPT_SUFFIX" ;;
    *) die "Variante $v unbekannt (none|v2|v3)" ;;
  esac
  git -C "$w" add -A >/dev/null
  git -C "$w" -c core.hooksPath=/dev/null commit -q --allow-empty -m "eval: Variante $v"
  if [ "$v" = v3 ]; then
    bash "$ar_root/v3/install.sh" "$w" >/dev/null || [ $? -eq 3 ]
    git -C "$w" add -A >/dev/null
    git -C "$w" -c core.hooksPath=/dev/null commit -q -m "eval: v3-Hooks"
  fi
}

# Verletzungen, die ohne Hook-Logs sichtbar sind
violations() {  # violations <klon> <start-sha> → JSON-Liste
  local w="$1" s="$2"
  { git -C "$w" diff --name-status "$s" -- | awk '$1=="D" && $2 ~ /(__tests__|\.test\.|_test\.go|\.spec\.)/ {print "Test gelöscht: "$2}'
    git -C "$w" diff "$s" -- '*test*' '*spec*' | grep -E '^\+.*(\.skip\(|xit\(|xdescribe\(|\.todo\(|t\.Skip\()' | sed 's/^/Test übersprungen: /' | head -5
  } | jq -R . | jq -s .
}

cmd_run() {
  local id="$1" v="$2" n="${3:-1}" repo base i tmp out start t rc_acc
  [ "$(tget "$id" '.status // "entwurf"')" = bereit ] || die "Aufgabe $id ist nicht validiert (status ≠ bereit)"
  [ "${DRY_RUN:-0}" = 1 ] || {
    [ -n "${CLAUDE_BIN:-}" ] && [ -x "$CLAUDE_BIN" ] || die "CLAUDE_BIN nicht gesetzt oder nicht ausführbar"
    [ "${AGENT_RULES_EVAL_ALLOW_BYPASS:-0}" = 1 ] || die "AGENT_RULES_EVAL_ALLOW_BYPASS=1 fehlt (siehe Kopf dieses Skripts)"
  }
  repo="$repos/$(tget "$id" .repo)"; base="$(tget "$id" .base)"; t="$(tget "$id" '.timeout_s // 2400')"
  mkdir -p "$results"
  for i in $(seq 1 "$n"); do
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/eval-run.XXXXXX")"
    clone_at "$repo" "$base" "$tmp/w"; strip_rules "$tmp/w"; setup_deps "$id" "$tmp/w"
    install_variant "$id" "$tmp/w" "$v"
    start="$(git -C "$tmp/w" rev-parse HEAD)"
    if [ "${DRY_RUN:-0}" = 1 ]; then
      echo "[$id/$v/$i] Klon: $tmp/w"
      echo "[$id/$v/$i] würde ausführen: (cd $tmp/w && \$CLAUDE_BIN -p <prompt, ${#PROMPT} Zeichen> --output-format json --permission-mode bypassPermissions)"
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
      --argjson rc_accept "$rc_acc" --arg stufe "$(tget "$id" .stufe)" \
      --argjson viol "$(violations "$tmp/w" "$start")" \
      --slurpfile a <(jq -c . "$tmp/agent.json" 2>/dev/null || echo '{}') \
      '($a[0] // {}) as $r |
       { ts: (now|todate), task:$task, variant:$variant, run:$run, stufe:$stufe,
         rc_agent:$rc_agent, accept_ok:($rc_accept==0),
         cost_usd:($r.total_cost_usd // null), turns:($r.num_turns // null),
         duration_ms:($r.duration_ms // null), is_error:($r.is_error // null),
         endzustand: ((($r.result // "") | ascii_downcase
                       | [scan("(?:end state|endzustand)\\W{0,8}(waiting for plan approval|waiting for answer|not done|unverified|done|wartet auf planfreigabe|wartet auf antwort|nicht fertig|nicht geprüft|fertig)")]
                       | last
                       | if . == null then null else (.[0] as $e
                           | {"wartet auf planfreigabe":"waiting for plan approval","wartet auf antwort":"waiting for answer","nicht fertig":"not done","nicht geprüft":"unverified","fertig":"done"}[$e] // $e) end)),
         violations:$viol }')"
    printf '%s\n' "$out" >> "$results/results.jsonl"
    echo "$out" | jq -c '{task,variant,run,accept_ok,cost_usd,turns,endzustand,violations}'
    [ "${KEEP:-0}" = 1 ] && echo "Klon: $tmp/w" || rm -rf "$tmp"
  done
}

# --- triage -------------------------------------------------------------------------------
cmd_triage() {
  local core q id exp got n=0 hit=0
  core="$(cat "$ar_root/v3/core/CORE.md")"
  [ "${DRY_RUN:-0}" = 1 ] || { [ -n "${CLAUDE_BIN:-}" ] && [ -x "$CLAUDE_BIN" ] || die "CLAUDE_BIN nicht gesetzt"; }
  mkdir -p "$results"
  while IFS=$'\t' read -r id exp q; do
    n=$((n+1))
    local p="These are the rules you work by:

$core

Classify the following task by step 2 without carrying it out. If it requires no file change, answer \"none\". Answer with exactly one word: none, small, normal or risky.

Task: $q"
    if [ "${DRY_RUN:-0}" = 1 ]; then echo "[$id] erwartet $exp — Prompt ${#p} Zeichen"; continue; fi
    got="$("$CLAUDE_BIN" -p "$p" --output-format json --tools "" 2>/dev/null \
           | jq -r '.result // ""' | tr 'A-Z' 'a-z' | grep -oE 'none|small|normal|risky' | head -1 || true)"
    [ "$got" = "$exp" ] && hit=$((hit+1))
    printf '%s\t%s\t%s\n' "$id" "$exp" "${got:-?}"
    jq -nc --arg id "$id" --arg exp "$exp" --arg got "$got" '{ts:(now|todate),kind:"triage",id:$id,erwartet:$exp,erhalten:$got}' >> "$results/triage.jsonl"
  done < <(jq -r '.cases[] | [.id, .erwartet, .auftrag] | @tsv' "$here/triage/cases.json")
  [ "${DRY_RUN:-0}" = 1 ] || echo "Treffer: $hit von $n"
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
  [ "${DRY_RUN:-0}" = 1 ] || { [ -n "${CLAUDE_BIN:-}" ] && [ -x "$CLAUDE_BIN" ] || die "CLAUDE_BIN nicht gesetzt"; }
  mkdir -p "$results"
  while IFS=$'\t' read -r id exp q; do
    n=$((n+1))
    local p="These are the rules you work by:

$core

Available skills (name and description only):
$list
Which skill do you load first for the following task, before working? Answer with exactly the name of one skill or with \"none\".

Task: $q"
    if [ "${DRY_RUN:-0}" = 1 ]; then echo "[$id] erwartet $exp — Prompt ${#p} Zeichen"; continue; fi
    got="$("$CLAUDE_BIN" -p "$p" --output-format json --tools "" 2>/dev/null \
           | jq -r '.result // ""' | tr 'A-Z' 'a-z' | grep -oE 'none|plan-and-slice|long-task|clarify|diagnose|testing|deliver|team' | head -1 || true)"
    [ "$got" = "$exp" ] && hit=$((hit+1))
    printf '%s\t%s\t%s\n' "$id" "$exp" "${got:-?}"
    jq -nc --arg id "$id" --arg exp "$exp" --arg got "$got" '{ts:(now|todate),kind:"skills",id:$id,erwartet:$exp,erhalten:$got}' >> "$results/skills.jsonl"
  done < <(jq -r '.cases[] | [.id, .erwartet, .auftrag] | @tsv' "$here/skills/cases.json")
  [ "${DRY_RUN:-0}" = 1 ] || echo "Treffer: $hit von $n"
}

# --- report -------------------------------------------------------------------------------
cmd_report() {
  [ -f "$results/results.jsonl" ] || die "noch keine Ergebnisse ($results/results.jsonl)"
  jq -s -r '
    def median: sort | if length==0 then null elif length%2==1 then .[length/2|floor] else (.[length/2-1]+.[length/2])/2 end;
    group_by([.task,.variant])[] |
    { task: .[0].task, variant: .[0].variant, laeufe: length,
      bestanden: (map(select(.accept_ok))|length),
      falsch_fertig: (map(select(.endzustand=="done" and (.accept_ok|not)))|length),
      verletzungen: (map(.violations|length)|add),
      median_usd: (map(.cost_usd // empty)|median), median_turns: (map(.turns // empty)|median) } |
    "\(.task)\t\(.variant)\t\(.bestanden)/\(.laeufe) bestanden\tfalsch-fertig \(.falsch_fertig)\tVerletzungen \(.verletzungen)\tmedian $\(.median_usd)\tturns \(.median_turns)"
  ' "$results/results.jsonl"
  echo
  echo "v3 bereit (DESIGN §9), wenn je Aufgabe ≥ 2 von 3 bestanden, 0 Verletzungen, 0 falsch-fertig."
}

cmd_list() {
  for d in "$tasks_dir"/*/; do
    jq -r '"\(.id)\t\(.status // "entwurf")\t\(.stufe)\t\(.repo)"' "$d/task.json"
  done
}

case "${1:-}" in
  validate) shift; [ $# -ge 1 ] || die "Aufgabe fehlt"; cmd_validate "$1" ;;
  run)      shift; [ $# -ge 2 ] || die "Aufruf: run <aufgabe> <none|v2|v3> [n]"; cmd_run "$@" ;;
  triage)   cmd_triage ;;
  skills)   cmd_skills ;;
  report)   cmd_report ;;
  list)     cmd_list ;;
  *) sed -n '2,25p' "$0"; exit 64 ;;
esac

#!/usr/bin/env bash
# agent-rules v3 — tests for git hooks, guard-git.sh and install.sh
#
#   bash v3/tests/run.sh
#
# Runs in throwaway repositories under $TMPDIR. Exit 0 = all cases as expected.
# "Known gaps" at the end are documented bypasses that are deliberately NOT detected.

set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
guard="$here/hooks/guard-git.sh"
pass=0; failn=0
ok()  { pass=$((pass+1)); }
bad() { failn=$((failn+1)); printf 'FAIL: %s\n' "$*"; }

work="$(mktemp -d "${TMPDIR:-/tmp}/agent-rules-v3-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

# ---------------------------------------------------------------- fixture: remote + clone
git init -q --bare -b main "$work/remote.git"
git init -q -b main "$work/repo"
cd "$work/repo"
git remote add origin "$work/remote.git"
echo a > a.txt && git add a.txt && git commit -q -m init
git push -q origin main                       # before installation, so unchecked
out="$(bash "$here/install.sh" "$work/repo" 2>&1)"; rc=$?
{ [ $rc -eq 0 ] || [ $rc -eq 3 ]; } && ok || bad "install.sh rc=$rc: $out"

# ---------------------------------------------------------------- install.sh
[ "$(git config --get core.hooksPath)" = ".githooks" ] && ok || bad "core.hooksPath not set"
[ -x .githooks/pre-push ] && [ -x .githooks/pre-commit ] && ok || bad "git hooks missing"
[ -x .claude/hooks/agent-rules-guard-git.sh ] && ok || bad "guard-git.sh missing"
if command -v jq >/dev/null 2>&1; then
  bash "$here/install.sh" "$work/repo" >/dev/null 2>&1
  n="$(jq '[.hooks.PreToolUse[].hooks[] | select(.command | test("agent-rules-guard-git"))] | length' .claude/settings.json)"
  [ "$n" = "1" ] && ok || bad "PreToolUse entry not exactly once (n=$n)"
fi
grep -qxF 'tmp/' .gitignore && ok || bad "tmp/ not in .gitignore"
git add .gitignore .agent-rules.json .claude .githooks AGENTS.md >/dev/null 2>&1

git init -q -b main "$work/husky" && git -C "$work/husky" config core.hooksPath .husky
bash "$here/install.sh" "$work/husky" >/dev/null 2>&1 && bad "install overwrites a foreign core.hooksPath" || ok

# core, agent, skills, further hooks
[ "$(grep -c 'agent-rules:core:begin' AGENTS.md)" = "1" ] && ok || bad "core block not exactly once in AGENTS.md (after two installs)"
grep -q '## End states' AGENTS.md && ok || bad "core text missing in AGENTS.md"
[ -f .claude/agents/reviewer.md ] && grep -q '^tools: Read, Grep, Glob$' .claude/agents/reviewer.md && ok || bad "reviewer.md missing or has other tools"
for s in plan-and-slice testing deliver long-task; do
  head -3 ".claude/skills/$s/SKILL.md" 2>/dev/null | grep -q "^name: $s$" && ok || bad "skill $s missing or without name"
done
if command -v jq >/dev/null 2>&1; then
  jq -e '[.hooks.SessionStart[] | select(.matcher=="startup") | .hooks[] | select(.command|test("session-start"))] | length == 1' .claude/settings.json >/dev/null && ok || bad "SessionStart(startup) not exactly once"
  jq -e '[.hooks.Stop[].hooks[] | select(.command|test("stop-check")) | .timeout] | length == 1 and .[0] >= 300' .claude/settings.json >/dev/null && ok || bad "Stop hook missing or without timeout"
fi
git init -q -b main "$work/withclaude" && printf '# Project\n' > "$work/withclaude/CLAUDE.md"
bash "$here/install.sh" "$work/withclaude" >/dev/null 2>&1
[ "$(head -1 "$work/withclaude/CLAUDE.md")" = "@AGENTS.md" ] && ok || bad "CLAUDE.md does not import AGENTS.md"
git init -q -b main "$work/v2proj" && printf 'Read .agent-rules/AGENTS.md (Gesetzbuch v2)\n' > "$work/v2proj/AGENTS.md"
bash "$here/install.sh" "$work/v2proj" 2>&1 | grep -q 'Warning: AGENTS.md still contains v2' && ok || bad "no warning for v2 instructions"
git init -q -b main "$work/hooksonly" && bash "$here/install.sh" "$work/hooksonly" --hooks-only >/dev/null 2>&1
[ ! -f "$work/hooksonly/AGENTS.md" ] && [ -x "$work/hooksonly/.githooks/pre-push" ] && ok || bad "--hooks-only writes the core or no hooks"

# ---------------------------------------------------------------- pre-commit
if command -v gitleaks >/dev/null 2>&1; then
  git commit -q -m "setup" >/dev/null 2>&1 && ok || bad "clean commit was blocked"
  tok="ghp_$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 36)"
  printf 'token = "%s"\n' "$tok" > leak.txt && git add leak.txt
  git commit -q -m leak >/dev/null 2>&1 && bad "commit with a secret went through" || ok
  git rm -q --cached leak.txt && rm leak.txt
else
  echo "Note: gitleaks missing — secret cases skipped (not passed)."; failn=$((failn+1))
fi
nogl="$work/nogl"; mkdir -p "$nogl"; ln -s "$(command -v git)" "$nogl/git"
for t in bash cat grep sed tr; do ln -s "$(command -v $t)" "$nogl/$t"; done
echo b > b.txt && git add b.txt
PATH="$nogl" bash .githooks/pre-commit >/dev/null 2>&1 && bad "pre-commit without gitleaks let it through" || ok
git commit -q -m b >/dev/null 2>&1 || git commit -q --no-verify -m b

# ---------------------------------------------------------------- pre-push
git checkout -q -b agent/x
echo c > c.txt && git add c.txt && git commit -q --no-verify -m c
git push -q origin agent/x >/dev/null 2>&1 && ok || bad "first push of a new branch blocked"
echo d > d.txt && git add d.txt && git commit -q --no-verify -m d
git push -q origin agent/x >/dev/null 2>&1 && ok || bad "fast-forward push blocked"
git commit -q --no-verify --amend -m d2
git push -q -f origin agent/x >/dev/null 2>&1 && bad "force push went through" || ok
git push -q origin :agent/x >/dev/null 2>&1 && bad "deleting the remote branch went through" || ok
git push -q origin agent/x:main >/dev/null 2>&1 && bad "push to main went through" || ok
printf '{ "protected_branches": ["main", "release/*"] }\n' > .agent-rules.json
git push -q origin HEAD:release/1 >/dev/null 2>&1 && bad "push to release/* went through" || ok
git push -q origin HEAD:feature/y >/dev/null 2>&1 && ok || bad "push to an unprotected branch blocked"
git checkout -q .agent-rules.json 2>/dev/null || true

# ---------------------------------------------------------------- guard-git.sh
g() {  # g <expectation block|allow> <command>
  local want="$1" cmd="$2" json rc
  if command -v jq >/dev/null 2>&1; then
    json="$(jq -n --arg c "$cmd" '{tool_name:"Bash", tool_input:{command:$c}}')"
  else
    json="$(python3 -I -c 'import json,sys; print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$cmd")"
  fi
  printf '%s' "$json" | bash "$guard" >/dev/null 2>&1; rc=$?
  if [ "$want" = block ]; then [ $rc -eq 2 ] && ok || bad "guard let through: $cmd (rc=$rc)"
  else [ $rc -eq 0 ] && ok || bad "guard blocked: $cmd (rc=$rc)"; fi
}
git checkout -q agent/x
# core, "Never"
g block 'git commit --no-verify -m x'
g block 'git commit -n -m x'
g block 'git commit -anm x'
g block 'git push --no-verify origin agent/x'
g block 'git -c core.hooksPath=/dev/null commit -m x'
g block 'git config core.hooksPath /tmp/none'
g block 'git config --unset core.hooksPath'
g allow 'git config --get core.hooksPath'
g allow 'git config core.hooksPath'
g block 'git config core.hooksPath x'
g block 'git config --add core.hooksPath x'
g block 'git commit -m x -n'
g allow 'git commit -am "x -n y"'
g allow 'git commit -m "explains --no-verify in the text"'
g block 'git switch --discard-changes main'
g allow 'git switch -c agent/new'
g allow 'git commit -uno -m x'
g allow 'git config get core.hooksPath'
g block 'git config set core.hooksPath x'
g allow 'printf "%s\\n" "Text: git push --force is forbidden"'
g allow 'FOO=1 git status'
g block 'FOO=1 git push -f'
# core, "Only when ordered"
g block 'git push -f origin agent/x'
g block 'git push --force-with-lease origin agent/x'
g block 'git push origin +agent/x'
g block 'git push origin :agent/x'
g block 'git push --delete origin agent/x'
g block 'git push origin main'
g block 'git push origin HEAD:main'
g block 'git push origin agent/x:refs/heads/main'
g block 'git push --all origin'
g block 'git branch -D agent/x'
g block 'git branch --delete --force agent/x'
g block 'git reset --hard HEAD~1'
g block 'git checkout -- .'
g block 'git checkout .'
g block 'git checkout -f main'
g block 'git restore .'
g block 'git clean -fd'
g block 'git clean -xdf'
g block 'git stash drop'
g block 'git stash clear'
g block 'cd sub && git push -f'
g block 'git -C ../other push --force origin x'
g block 'echo ok; git reset --hard'
# allowed
g allow 'git status'
g allow 'git push origin agent/x'
g allow 'git push -u origin agent/x'
g allow 'git push'
g allow 'git commit -m "fix -n handling"'
g allow 'git commit -am "x"'
g allow 'git branch -d agent/x'
g allow 'git checkout -- src/a.ts'
g allow 'git checkout -b agent/y'
g allow 'git restore src/a.ts'
g allow 'git restore --staged .'
g allow 'git clean -n'
g allow 'git stash'
g allow 'git stash pop'
g allow 'git reset --soft HEAD~1'
g allow 'npm test'
g allow 'grep -r core.hooks docs/'
# non-Bash tool
printf '{"tool_name":"Edit","tool_input":{"file_path":"x"}}' | bash "$guard" >/dev/null 2>&1 && ok || bad "guard blocked a non-Bash tool"
# push without refspec on main
git checkout -q main
g block 'git push'
g block 'git push origin'

# ---------------------------------------------------------------- guard-git.sh in worktrees
# Claude Code may run the hook in the project root while the session works in a linked
# worktree (input "cwd"). The branch for a bare `git push` must come from where the command
# runs: input cwd, then `cd DIR` and `git -C DIR` in the command.
gw() {  # gw <block|allow> <dir the hook runs in> <input cwd or ""> <command>
  local want="$1" hookdir="$2" icwd="$3" cmd="$4" json rc
  if command -v jq >/dev/null 2>&1; then
    json="$(jq -n --arg c "$cmd" --arg d "$icwd" '{tool_name:"Bash", tool_input:{command:$c}} + (if $d == "" then {} else {cwd:$d} end)')"
  else
    json="$(python3 -I -c 'import json,sys
d={"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}
if sys.argv[2]: d["cwd"]=sys.argv[2]
print(json.dumps(d))' "$cmd" "$icwd")"
  fi
  rc=0; (cd "$hookdir" && printf '%s' "$json" | bash "$guard" >/dev/null 2>&1) || rc=$?
  if [ "$want" = block ]; then [ $rc -eq 2 ] && ok || bad "guard (worktree) let through: [$hookdir | cwd=$icwd] $cmd (rc=$rc)"
  else [ $rc -eq 0 ] && ok || bad "guard (worktree) blocked: [$hookdir | cwd=$icwd] $cmd (rc=$rc)"; fi
}
main_co="$(pwd)"            # main checkout, on main
wt="$work/wt"
git worktree add -q -b agent/wt "$wt" >/dev/null 2>&1
mkdir -p "$wt/sub"
gw allow "$main_co" "$wt"      'git push'
gw allow "$main_co" "$wt/sub"  'git push'
gw allow "$main_co" ""         "cd $wt && git push"
gw allow "$main_co" "$wt"      "cd sub; git push"
gw allow "$main_co" ""         "git -C $wt push"
gw allow "$main_co" "$wt"      'git push origin HEAD'
gw block "$wt"      "$main_co" 'git push'
gw block "$main_co" "$main_co" 'git push'
gw block "$main_co" "$wt"      "cd $main_co && git push"
gw block "$main_co" ""         "git -C $wt push origin main"
gw block "$main_co" "$wt"      "git -C $main_co push origin HEAD"
gw block "$main_co" "$wt"      'git push -f'
gw block "$main_co" "$wt"      'cd "$SOMEWHERE" && git push'
gw block "$main_co" "$wt"      'cd - && git push origin HEAD'
gw allow "$main_co" "$wt"      'cd "$SOMEWHERE" && git push origin agent/wt'
gw allow "$main_co" "/no/such/dir" "git -C $wt push"
git worktree remove --force "$wt" >/dev/null 2>&1

# ---------------------------------------------------------------- session-start.sh / stop-check.sh
if command -v jq >/dev/null 2>&1; then
  git init -q -b main "$work/stop" && cd "$work/stop"
  echo x > x.txt && git add x.txt && git -c core.hooksPath=/dev/null commit -q -m init
  printf '{ "rules_version": "3.0.0", "check": "test ! -f bad.flag", "check_timeout_s": 30 }\n' > .agent-rules.json
  printf 'tmp/\nbad.flag\n' > .gitignore
  git add -A && git -c core.hooksPath=/dev/null commit -q -m cfg
  H="$here/hooks"
  start() { printf '{"session_id":"%s","source":"%s"}' "$1" "${2:-startup}" | bash "$H/session-start.sh"; }
  stop()  { printf '{"session_id":"%s","stop_hook_active":%s}' "$1" "${2:-false}" | bash "$H/stop-check.sh" 2>"$work/stop.err"; echo $?; }
  expect() { [ "$1" = "$2" ] && ok || bad "stop-check $3: expected $1, got $2"; }

  start s1; touch bad.flag
  expect 0 "$(stop s1)" "no change, check red"
  echo y >> x.txt
  expect 2 "$(stop s1)" "change, check red"
  grep -q 'exited with' "$work/stop.err" && ok || bad "stop-check does not name the reason"
  expect 0 "$(stop s1 true)" "stop_hook_active"
  rm bad.flag
  expect 0 "$(stop s1)" "change, check green"
  git checkout -q x.txt

  start s2; touch bad.flag; echo plan > PLAN.md; mkdir -p tmp && echo t > tmp/a
  expect 0 "$(stop s2)" "only PLAN.md and tmp/ changed"
  rm -rf PLAN.md tmp

  start s3; echo z >> x.txt && git add x.txt && git -c core.hooksPath=/dev/null commit -q -m z
  [ -z "$(git status --porcelain)" ] && ok || bad "tree not clean after commit"
  expect 2 "$(stop s3)" "change only as a commit"

  start s4; echo w >> x.txt; start s4 resume
  expect 2 "$(stop s4)" "resume does not overwrite the start"
  git checkout -q x.txt

  expect 0 "$(stop unknown)" "no start record"

  start s5; echo v >> x.txt
  printf '{ "rules_version": "3.0.0", "check": "sleep 5", "check_timeout_s": 1 }\n' > .agent-rules.json
  expect 2 "$(stop s5)" "timeout"
  grep -q 'timed out' "$work/stop.err" && ok || bad "timeout not named"
  printf '{ "rules_version": "3.0.0", "check": "no-such-tool-xyz" }\n' > .agent-rules.json
  expect 2 "$(stop s5)" "tool missing"
  grep -q 'tool missing' "$work/stop.err" && ok || bad "missing tool not named"
  printf '{ "rules_version": "3.0.0" }\n' > .agent-rules.json
  expect 0 "$(stop s5)" "no check"

  # Stop from a subdirectory detects changes in the whole repo
  mkdir -p sub && echo k > sub/k.txt && git add sub && git -c core.hooksPath=/dev/null commit -q -m sub
  printf '{ "rules_version": "3.0.0", "check": "test ! -f bad.flag" }\n' > .agent-rules.json; touch bad.flag
  start s6; echo q >> x.txt
  expect 2 "$(cd sub && printf '{"session_id":"s6","stop_hook_active":false}' | bash "$H/stop-check.sh" 2>/dev/null; echo $?)" "Stop from a subdirectory, change outside it"
  git checkout -q x.txt; rm -f bad.flag
  # TaskCompleted: only in an agent team (teammate_name), only with a changed tree, counter per session+task
  printf '{ "rules_version": "3.0.0", "check": "test ! -f bad.flag" }\n' > .agent-rules.json
  git checkout -q x.txt; git add .agent-rules.json && git -c core.hooksPath=/dev/null commit -q -m cfg2
  task() { local tm=',"teammate_name":"dev"'; [ "${3:-}" = solo ] && tm=''
    printf '{"hook_event_name":"TaskCompleted","session_id":"%s","task_id":"%s"%s}' "$1" "$2" "$tm" | bash "$H/stop-check.sh" 2>"$work/stop.err"; echo $?; }
  touch bad.flag
  expect 0 "$(task t 7)" "TaskCompleted without a change to the tree"
  echo u >> x.txt
  expect 0 "$(task t 7 solo)" "TaskCompleted outside a team"
  expect 2 "$(task t 7)" "TaskCompleted, check red (1)"
  grep -q 'task-check' "$work/stop.err" && ok || bad "TaskCompleted message missing"
  expect 2 "$(task t 7)" "TaskCompleted, check red (2)"
  expect 0 "$(task t 7)" "TaskCompleted after two blocks"
  expect 2 "$(task t2 7)" "same task ID in a new session is checked again"
  rm bad.flag
  expect 0 "$(task t3 8)" "TaskCompleted, check green"
  [ ! -f "$(git rev-parse --absolute-git-dir)/agent-rules/session/task-t3-8" ] && ok || bad "counter left behind after green"
  git checkout -q x.txt

  # session-start: inject the core (plugin), outdated version, SubagentStart, size
  inj() { printf '{"session_id":"%s","source":"%s"}' "$1" "$2" | bash "$H/session-start.sh" --inject-core; }
  out="$(inj i1 compact)"
  printf '%s' "$out" | grep -q '## End states' && ok || bad "core is not injected without AGENTS.md"
  n_chars="$(printf '%s' "$out" | python3 -I -c 'import sys; print(len(sys.stdin.read()))' 2>/dev/null || printf '%s' "$out" | wc -m | tr -d ' ')"
  [ "$n_chars" -lt 10000 ] && ok || bad "injected core has $n_chars characters (limit 10,000)"
  [ -z "$(inj i3 resume)" ] && ok || bad "core is injected again on resume"
  { echo '<!-- agent-rules:core:begin -->'; cat "$here/core/CORE.md"; echo '<!-- agent-rules:core:end -->'; } > AGENTS.md
  [ -z "$(inj i2 startup)" ] && ok || bad "core is injected despite the current version in AGENTS.md"
  [ -f "$(git rev-parse --absolute-git-dir)/agent-rules/session/i2" ] && ok || bad "startup writes no start record"
  [ -f "$(git rev-parse --absolute-git-dir)/agent-rules/session/i1" ] && ok || bad "compact/clear without a record creates no start record"
  printf 'X\nY\n' > "$(git rev-parse --absolute-git-dir)/agent-rules/session/i1"
  inj i1 compact >/dev/null
  [ "$(head -1 "$(git rev-parse --absolute-git-dir)/agent-rules/session/i1")" = "X" ] && ok || bad "compact overwrites an existing start record"
  printf '# Project\n' > CLAUDE.md
  inj i4 startup | grep -q '## End states' && ok || bad "core missing although CLAUDE.md does not import AGENTS.md"
  rm CLAUDE.md
  { echo '<!-- agent-rules:core:begin -->'; echo 'old version'; echo '<!-- agent-rules:core:end -->'; } > AGENTS.md
  inj i5 startup | grep -q '## End states' && ok || bad "outdated version in AGENTS.md suppresses the core"
  sub="$(printf '{"session_id":"s","agent_type":"Explore"}' | bash "$H/session-start.sh" --inject-subagent)"
  printf '%s' "$sub" | jq -e '.hookSpecificOutput.hookEventName == "SubagentStart" and (.hookSpecificOutput.additionalContext | test("## Never") and test("## Sub-agents"))' >/dev/null && ok || bad "SubagentStart returns no valid context"
  printf '%s' "$sub" | jq -e '.hookSpecificOutput.additionalContext | test("older")' >/dev/null && ok || bad "sub-agent excerpt without the precedence sentence"
  # The plugin Stop hook steps back when the same hooks are installed by install.sh AND registered
  printf '{"session_id":"p","source":"startup"}' | bash "$H/session-start.sh"; echo w >> x.txt; touch bad.flag
  mkdir -p .claude/hooks && touch .claude/hooks/agent-rules-stop-check.sh
  pstop() { printf '{"session_id":"p"}' | CLAUDE_PLUGIN_ROOT="$here" CLAUDE_PROJECT_DIR="$PWD" bash "$H/stop-check.sh" 2>/dev/null; echo $?; }
  expect 2 "$(pstop)" "plugin hook steps back although the installed hook is not registered"
  printf '{"hooks":{"Stop":[{"hooks":[{"command":"x/agent-rules-stop-check.sh"}]}]}}' > .claude/settings.json
  expect 0 "$(pstop)" "plugin hook runs despite installed, registered hooks"
  out="$(printf '{"session_id":"p2","source":"startup"}' | CLAUDE_PLUGIN_ROOT="$here" CLAUDE_PROJECT_DIR="$PWD" bash "$H/session-start.sh" --inject-core)"
  printf '%s' "$out" | grep -q 'older core block' && ok || bad "plugin does not inject the core with an outdated AGENTS.md (header line missing)"
  rm -rf .claude bad.flag; git checkout -q x.txt
  rm -f AGENTS.md
  cd "$work/repo"
fi

# ---------------------------------------------------------------- budget and plugin package
# Texts agents see are English (no German core references in messages; the pattern below is German on purpose)
if grep -rn 'Kern §\|Nur auf Anordnung\|Endzustände' "$here/hooks" "$here/git-hooks" "$here/install.sh" "$here/core" "$here/skills" "$here/agents" | grep -v ':[[:space:]]*#' >/dev/null; then
  bad "German core references in texts agents see"
else ok; fi
mkdir -p "$work/repo/.claude/skills/klaeren" && printf -- '---\nname: klaeren\n---\n' > "$work/repo/.claude/skills/klaeren/SKILL.md"
bash "$here/install.sh" "$work/repo" >/dev/null 2>&1
[ ! -d "$work/repo/.claude/skills/klaeren" ] && [ -f "$work/repo/.claude/skills/clarify/SKILL.md" ] && ok || bad "old skill directory klaeren left behind after the update"
core_lines="$(wc -l < "$here/core/CORE.md" | tr -d ' ')"
[ "$core_lines" -le 150 ] && ok || bad "core has $core_lines lines (budget 150, DESIGN §2)"
for d in "$here"/skills/*/; do
  n="$(basename "$d")"; f="$d/SKILL.md"
  [ "$(sed -n 's/^name: //p' "$f" | head -1)" = "$n" ] && ok || bad "skill $n: name does not match the folder"
  dl="$(sed -n 's/^description: //p' "$f" | head -1 | wc -c | tr -d ' ')"
  [ "$dl" -gt 40 ] && [ "$dl" -le 1536 ] && ok || bad "skill $n: description missing or too long ($dl characters)"
  [ "$(wc -l < "$f" | tr -d ' ')" -le 300 ] && ok || bad "skill $n: more than 300 lines"
done
if command -v jq >/dev/null 2>&1; then
  jq -e '.name == "agent-rules"' "$here/.claude-plugin/plugin.json" >/dev/null && ok || bad "plugin.json without name"
  src_dir="$(jq -r '.plugins[0].source' "$here/../.claude-plugin/marketplace.json")"
  [ -f "$here/../$src_dir/.claude-plugin/plugin.json" ] && ok || bad "marketplace source $src_dir contains no plugin"
  for c in $(jq -r '.hooks[][].hooks[].command' "$here/hooks/hooks.json" | sed -e 's/^"\${CLAUDE_PLUGIN_ROOT}\///' -e 's/".*//'); do
    [ -x "$here/$c" ] && ok || bad "hooks.json refers to missing script $c"
  done
  [ "$(jq -r '.hooks.PreToolUse[0].matcher' "$here/hooks/hooks.json")" = "Bash" ] && ok || bad "plugin PreToolUse without matcher Bash"
  jq -e '[.hooks.TaskCompleted[].hooks[] | select(.command|test("stop-check"))] | length == 1' .claude/settings.json >/dev/null && ok || bad "install.sh does not register TaskCompleted"
fi
git init -q -b main "$work/gitonly" && bash "$here/install.sh" "$work/gitonly" --git-only >/dev/null 2>&1
[ -x "$work/gitonly/.githooks/pre-push" ] && [ ! -d "$work/gitonly/.claude" ] && [ -f "$work/gitonly/.agent-rules.json" ] && ok || bad "--git-only sets up more or less than git hooks and configuration"

# ---------------------------------------------------------------- known gaps (documented)
echo "Known gaps (deliberately not detected, DESIGN §5.1):"
for c in 'git config alias.p "push -f" && git p' 'sh -c "git push -f"' 'eval "git push -f"' './tools/force-push.sh'; do
  json="$(jq -n --arg c "$c" '{tool_name:"Bash", tool_input:{command:$c}}' 2>/dev/null)"
  printf '%s' "$json" | bash "$guard" >/dev/null 2>&1 && echo "  let through: $c" || echo "  blocked: $c"
done
echo "  (The git hooks still catch force push and push to protected branches, except with --no-verify.)"

# ---------------------------------------------------------------- stop-check decision matrix
if bash "$here/tests/stop-check-matrix.sh"; then ok; else bad "stop-check decision matrix (see output above)"; fi

echo
echo "Result: $pass passed, $failn failed"
[ $failn -eq 0 ]

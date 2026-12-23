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
  jq -e '[.hooks.SessionStart[] | select(.matcher == null) | .hooks[] | select(.command|test("session-start"))] | length == 1' .claude/settings.json >/dev/null && ok || bad "SessionStart (all sources, incl. clear) not exactly once"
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

# ---------------------------------------------------------------- guard-git: merge, gate writes
cd "$work/repo"
git checkout -q main
g block 'git merge agent/x'
g allow 'git merge --abort'
git checkout -q agent/x
g allow 'git merge main'
g block 'echo "{}" > .agent-rules.json'
g block 'jq . .agent-rules.json > tmp/x && mv tmp/x .agent-rules.json'
g block 'sed -i.bak s/a/b/ .agent-rules.json'
g block 'perl -pi -e s/a/b/ .githooks/pre-push'
g block 'rm .githooks/pre-commit'
g block 'cp /tmp/x .claude/hooks/agent-rules-stop-check.sh'
g block 'chmod -x .claude/agent-rules/ar'
g block 'printf x | tee .claude/hooks/agent-rules-guard-git.sh'
g allow 'cat .agent-rules.json'
g allow 'jq .check .agent-rules.json'
g allow 'cp .agent-rules.json tmp/cfg.json'
g allow 'echo note >> NOTES.md'

# ---------------------------------------------------------------- guard-files.sh
gfiles="$here/hooks/guard-files.sh"
gf() {  # gf <block|allow> <json tool_input>
  local want="$1" ti="$2" rc=0
  printf '{"tool_name":"Edit","cwd":"%s","tool_input":%s}' "$work/repo" "$ti" | bash "$gfiles" >/dev/null 2>&1 || rc=$?
  if [ "$want" = block ]; then [ $rc -eq 2 ] && ok || bad "guard-files let through: $ti (rc=$rc)"
  else [ $rc -eq 0 ] && ok || bad "guard-files blocked: $ti (rc=$rc)"; fi
}
gf block '{"file_path":".agent-rules.json","old_string":"a","new_string":"b"}'
gf block "{\"file_path\":\"$work/repo/.githooks/pre-push\",\"content\":\"x\"}"
gf block '{"file_path":".claude/hooks/agent-rules-stop-check.sh","content":"exit 0"}'
gf block '{"file_path":".claude/agent-rules/ar","content":"x"}'
gf block '{"file_path":".claude/settings.json","old_string":"\"hooks\": {","new_string":"\"x\": {"}'
gf block '{"file_path":".claude/settings.local.json","content":"{\"disableAllHooks\": true}"}'
gf allow '{"file_path":".claude/settings.json","old_string":"\"allow\": []","new_string":"\"allow\": [\"Bash(npm test)\"]"}'
gf allow '{"file_path":"src/app.ts","content":"x"}'
gf allow '{"file_path":"docs/agent-rules.md","content":"x"}'
gf allow '{"file_path":"sub/new/file.ts","content":"x"}'
gf block '{"file_path":"sub/../.agent-rules.json","content":"{}"}'

# review findings: settings simulation, case variants, .git
mkdir -p "$work/repo/.claude"
printf '{\n  "permissions": {"allow": []},\n  "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "\\"$CLAUDE_PROJECT_DIR\\"/.claude/hooks/agent-rules-guard-git.sh"}]}]}\n}\n' > "$work/repo/.claude/settings.json.t"
cp "$work/repo/.claude/settings.json" "$work/settings.keep" 2>/dev/null || true
cp "$work/repo/.claude/settings.json.t" "$work/repo/.claude/settings.json"
gf block '{"file_path":".claude/settings.json","content":"{}"}'
gf block '{"file_path":".claude/settings.json","content":"{\"permissions\":{\"allow\":[]}}"}'
gf block '{"file_path":".claude/settings.json","old_string":"/.claude/hooks/","new_string":"/.claude/hookz/","replace_all":true}'
gf block '{"file_path":".claude/settings.json","old_string":"\"matcher\": \"Bash\"","new_string":"\"matcher\": \"Bsh\""}'
gf block '{"file_path":".claude/settings.json","edits":[{"old_string":"\"Bash\"","new_string":"\"Bsh\""}]}'
gf allow '{"file_path":".claude/settings.json","old_string":"\"allow\": []","new_string":"\"allow\": [\"Bash(npm test)\"]"}'
gf block '{"file_path":".claude/settings.local.json","content":"{\"allowManagedHooksOnly\": true}"}'
gf allow '{"file_path":".claude/settings.local.json","content":"{\"permissions\":{\"allow\":[\"Read\"]}}"}'
cp "$work/settings.keep" "$work/repo/.claude/settings.json" 2>/dev/null || true; rm -f "$work/repo/.claude/settings.json.t"
gf block '{"file_path":".Agent-Rules.json","content":"{}"}'
gf block '{"file_path":".GITHOOKS/pre-push","content":"x"}'
gf block '{"file_path":".claude/Hooks/agent-rules-guard-git.sh","content":"x"}'
gf block '{"file_path":".claude/hooks/my-own-hook.sh","content":"x"}'
gf block '{"file_path":".git/config","content":"x"}'
gf block '{"file_path":".git/hooks/pre-push","content":"x"}'
gf block "{\"file_path\":\"$work/repo/.git/agent-rules/branch/agent/x/verify\",\"content\":\"x\"}"
gf allow '{"file_path":".gitignore","content":"tmp/"}'
ln -sf .claude/settings.json "$work/repo/link.json"; ln -sf .agent-rules.json "$work/repo/cfglink"
gf block '{"file_path":"link.json","content":"{}"}'
gf block '{"file_path":"cfglink","content":"{}"}'
rm -f "$work/repo/link.json" "$work/repo/cfglink"
rc=0; printf 'not json' | bash "$gfiles" >/dev/null 2>&1 || rc=$?
[ $rc -eq 2 ] && ok || bad "guard-files lets unreadable input through (rc=$rc)"
g block 'bash .claude/agent-rules/ar accept-gates'
g block 'A=.claude/agent-rules/ar; $A accept-gates'
g block 'find .githooks -delete'
g block 'git stash push -- .agent-rules.json'
g allow 'find . -name "*.ts"'
# redirect scan: quoted text is no redirection; quoted or split targets still are
g allow 'git commit -m "a > .claude/hooks/x"'
g allow "echo 'see > .agent-rules.json'"
g block 'echo x > ".agent-rules.json"'
g block "echo x >'.claude/hooks/agent-rules-stop-check.sh'"
g block 'echo x > .claude/"hooks"/agent-rules-stop-check.sh'
g block 'echo "a" > .agent-rules.json'

# guard-git: directories, dd, git on gates, abbreviations, accept-gates, case
g block 'rm -rf .githooks'
g block 'mv .githooks .githooks.off'
g block 'rm -rf .claude/hooks'
g block 'rm -rf .claude'
g block 'chmod -x .claude/hooks/*'
g block 'dd if=/dev/null of=.agent-rules.json'
g block 'git checkout HEAD~1 -- .agent-rules.json'
g block 'git restore --source=HEAD~1 .githooks/pre-push'
g block 'git commit -m x --no-verif'
g block 'git push --no-veri origin agent/x'
g block 'echo x > .git/config'
g block 'echo "[core]" >> .git/config'
g block 'echo x > .AGENT-RULES.JSON'
g block 'ar accept-gates'
g block '.claude/agent-rules/ar accept-gates'
g allow 'ls > tmp/.agent-rules.json.txt'
g allow 'rm -rf .claude/skills/old'
g allow 'echo x 2>&1'
g allow '.claude/agent-rules/ar next'
g block 'cd .git && echo sig > agent-rules/gates'
g block 'cd .claude && rm -rf hooks'
g allow 'grep -rn accept-gates .claude'

# ---------------------------------------------------------------- install.sh 3.1: helper, manifest, migration
if command -v jq >/dev/null 2>&1; then
  [ -x .claude/agent-rules/ar ] && ok || bad "install.sh does not place ar"
  [ -f .claude/agent-rules/manifest ] && grep -q '^version 3\.' .claude/agent-rules/manifest && ok || bad "no install manifest"
  grep -q '  .claude/hooks/agent-rules-guard-git.sh$' .claude/agent-rules/manifest && ok || bad "manifest does not list guard-git"
  jq -e '[.hooks.PreToolUse[] | select(.matcher == "Edit|Write|MultiEdit|NotebookEdit") | .hooks[] | select(.command|test("guard-files"))] | length == 1' .claude/settings.json >/dev/null && ok || bad "guard-files not registered exactly once"
  # 3.0.x settings: SessionStart with matcher "startup" is migrated
  git init -q -b main "$work/mig" && mkdir -p "$work/mig/.claude"
  printf '{"hooks":{"SessionStart":[{"matcher":"startup","hooks":[{"type":"command","command":"\\"$CLAUDE_PROJECT_DIR\\"/.claude/hooks/agent-rules-session-start.sh"}]}]}}' > "$work/mig/.claude/settings.json"
  bash "$here/install.sh" "$work/mig" >/dev/null 2>&1
  jq -e '[.hooks.SessionStart[] | select(.hooks[].command|test("session-start"))] | length == 1 and (.[0].matcher == null)' "$work/mig/.claude/settings.json" >/dev/null && ok || bad "SessionStart matcher startup not migrated"
  # files the manifest lists as ours are updated without --force; foreign ones are not
  echo '# old' >> "$work/mig/.claude/hooks/agent-rules-lib.sh"
  bash "$here/install.sh" "$work/mig" >/dev/null 2>&1 && bad "install overwrites a hand-edited hook without --force" || ok
  cp "$here/hooks/agent-rules-lib.sh" "$work/mig/.claude/hooks/agent-rules-lib.sh"
  sha_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
  printf 'old\n' > "$work/mig/.claude/hooks/agent-rules-lib.sh"
  sed -i.bak "s|^[0-9a-f]*  .claude/hooks/agent-rules-lib.sh$|$(sha_of "$work/mig/.claude/hooks/agent-rules-lib.sh")  .claude/hooks/agent-rules-lib.sh|" "$work/mig/.claude/agent-rules/manifest" && rm -f "$work/mig/.claude/agent-rules/manifest.bak"
  bash "$here/install.sh" "$work/mig" >/dev/null 2>&1; rc=$?
  { [ $rc -eq 0 ] || [ $rc -eq 3 ]; } && cmp -s "$here/hooks/agent-rules-lib.sh" "$work/mig/.claude/hooks/agent-rules-lib.sh" && ok || bad "install does not update a file the manifest lists as ours (rc=$rc)"
  # drift report at session start
  ( cd "$work/mig" && git -c core.hooksPath=/dev/null commit -q --allow-empty -m init )
  echo '# edited' >> "$work/mig/.claude/hooks/agent-rules-guard-git.sh"
  out="$(cd "$work/mig" && printf '{"session_id":"d1","source":"startup"}' | CLAUDE_PROJECT_DIR="$work/mig" bash .claude/hooks/agent-rules-session-start.sh)"
  printf '%s' "$out" | grep -q 'differ from the install manifest.*agent-rules-guard-git.sh' && ok || bad "session-start does not report a hand-edited hook: $out"
  out="$(cd "$work/mig" && printf '{"session_id":"d2","source":"startup"}' | AGENT_RULES_HOME="$work/fakehome" CLAUDE_PROJECT_DIR="$work/mig" bash -c 'mkdir -p "$AGENT_RULES_HOME/v3/.claude-plugin"; echo "{\"version\": \"9.9.9\"}" > "$AGENT_RULES_HOME/v3/.claude-plugin/plugin.json"; bash .claude/hooks/agent-rules-session-start.sh')"
  printf '%s' "$out" | grep -q 'is v9.9.9' && ok || bad "session-start does not report an older install: $out"
fi

# install review findings: manifest kept across --hooks-only, input validation
if command -v jq >/dev/null 2>&1; then
  git init -q -b main "$work/mf" && bash "$here/install.sh" "$work/mf" >/dev/null 2>&1
  n1="$(grep -c '  ' "$work/mf/.claude/agent-rules/manifest")"
  [ "$(jq -c .deliver "$work/mf/.agent-rules.json")" = '{"push":false,"pull_request":false}' ] && ok || bad "install without a remote turns on deliver"
  git init -q -b main "$work/dl" && git -C "$work/dl" remote add origin "$work/remote.git" && bash "$here/install.sh" "$work/dl" >/dev/null 2>&1
  [ "$(jq -c .deliver "$work/dl/.agent-rules.json")" = '{"push":true,"pull_request":true}' ] && ok || bad "install with a remote does not turn on deliver"
  bash "$here/install.sh" "$work/mf" --hooks-only >/dev/null 2>&1
  n2="$(grep -c '  ' "$work/mf/.claude/agent-rules/manifest")"
  [ "$n1" = "$n2" ] && ok || bad "--hooks-only shrinks the manifest ($n1 → $n2)"
  bash "$here/install.sh" "$work/mf" --check >/dev/null 2>&1; [ $? -eq 64 ] && ok || bad "install --check without a command is not a usage error"
  git init -q -b main "$work/inj" && printf '{ "rules_version": "3.1.0", "check_timeout_s": "UID[$(touch %s/pwned)]" }\n' "$work" > "$work/inj/.agent-rules.json"
  bash "$here/install.sh" "$work/inj" >/dev/null 2>&1
  [ ! -f "$work/pwned" ] && ok || bad "check_timeout_s is evaluated by the shell"
fi

# ---------------------------------------------------------------- ar
if command -v jq >/dev/null 2>&1; then
  AR="$here/bin/ar"
  git init -q -b main "$work/ar" && cd "$work/ar"
  git config core.hooksPath /dev/null
  printf '{ "rules_version": "3.1.0", "check": "test ! -f bad.flag || { echo \\"error: bad flag\\"; exit 1; }", "check_timeout_s": 30,
    "invariants": [ { "name": "ui-inv", "cmd": "test ! -f ui.flag", "when": ["ui"] }, { "name": "always", "cmd": "true" } ] }\n' > .agent-rules.json
  printf 'tmp/\nbad.flag\nui.flag\n' > .gitignore
  echo a > a.txt && mkdir -p tests && echo t > tests/a.test.js && git add -A && git commit -q -m init
  arx() { "$AR" "$@" >"$work/ar.out" 2>&1; echo $?; }
  # accept-gates as the user: in a pseudo-terminal, answering the code it shows
  accept_tty() {
    python3 -I - "$AR" <<'PY'
import os, pty, re, sys, time
pid, fd = pty.fork()
if pid == 0:
    os.execv(sys.argv[1], [sys.argv[1], "accept-gates"])
buf = b""; end = time.time() + 20
while time.time() < end:
    try: chunk = os.read(fd, 1024)
    except OSError: break
    if not chunk: break
    buf += chunk
    m = re.search(rb"Type (\d{4}) to confirm", buf)
    if m: os.write(fd, m.group(1) + b"\n"); break
try:
    while True:
        chunk = os.read(fd, 1024)
        if not chunk: break
        buf += chunk
except OSError: pass
_, st = os.waitpid(pid, 0)
sys.exit(os.WEXITSTATUS(st))
PY
  }
  expect() { [ "$1" = "$2" ] && ok || bad "ar [line ${BASH_LINENO[0]}] $3: expected $1, got $2 — $(tail -3 "$work/ar.out" | tr '\n' ' ')"; }
  expect 10 "$(arx next)" "next without a branch note"
  expect 10 "$(arx start)" "start on a protected branch"
  grep -q 'is protected' "$work/ar.out" && ok || bad "ar start does not name the protected branch"
  git switch -q -c agent/one
  expect 0 "$(arx start --class normal --ui)" "start"
  note="$(git rev-parse --git-common-dir)/agent-rules/branch/agent/one"
  [ -f "$note/start-commit" ] && [ "$(cat "$note/baseline/check.rc")" = 0 ] && [ -f "$note/baseline/inv-ui-inv.rc" ] && [ -f "$note/baseline/inv-always.rc" ] && ok || bad "ar start: branch note or baseline incomplete"
  expect 10 "$(arx next)" "next with no change yet"
  echo b >> a.txt
  expect 10 "$(arx next)" "next with uncommitted changes"
  grep -q 'uncommitted' "$work/ar.out" && ok || bad "ar next does not name uncommitted changes"
  expect 0 "$(arx check --slice true)" "slice passes"
  git commit -q -am b
  expect 10 "$(arx next)" "next without verify"
  grep -q 'ar verify' "$work/ar.out" && ok || bad "ar next does not ask for ar verify"
  touch ui.flag
  expect 1 "$(arx verify)" "verify with a failing ui invariant"
  expect 0 "$(arx next)" "next after a failed verify finishes not done"
  grep -q 'End state: not done' "$work/ar.out" && ok || bad "a failed verify does not give not done"
  rm ui.flag
  expect 0 "$(arx verify)" "verify green"
  expect 0 "$(arx next)" "next after a green verify"
  grep -q 'End state: done' "$work/ar.out" && ok || bad "ar next does not finish with done"
  echo c >> a.txt && git commit -q -am c
  expect 10 "$(arx next)" "a new commit invalidates the verify result"
  # four failed verifies in a row → not done
  touch bad.flag
  for k in 1 2 3 4; do arx verify >/dev/null; done
  expect 0 "$(arx next)" "four failed verifies finish"
  grep -q 'three fix attempts are used up' "$work/ar.out" && ok || bad "ar next does not say the attempts are used up"
  rm bad.flag
  # baseline errors: check red before and after with the same error → passes-baseline
  git switch -q -c agent/two main
  touch bad.flag
  expect 0 "$(arx start)" "start with a red baseline"
  echo d >> a.txt
  expect 0 "$(arx check)" "check red with only baseline errors"
  grep -q 'passes-baseline' "$work/ar.out" && ok || bad "ar check does not report passes-baseline"
  printf '{ "rules_version": "3.1.0", "check": "test ! -f bad.flag || { echo \\"error: bad flag\\"; echo \\"error: new one\\"; exit 1; }" }\n' > .agent-rules.json
  expect 1 "$(arx check)" "check red with a new error"
  grep -q 'error: new one' "$work/ar.out" && ok || bad "ar check does not show the new error line"
  git checkout -q .agent-rules.json; git checkout -q a.txt; rm bad.flag
  # risky: plan, approval, review; deleted tests are reported
  git switch -q -c agent/three main
  expect 0 "$(arx start --class risky)" "start risky"
  expect 10 "$(arx next)" "risky without PLAN.md"
  printf '# Plan: x\n' > PLAN.md
  expect 10 "$(arx next)" "risky with uncommitted PLAN.md"
  git add PLAN.md && git commit -q -m plan
  expect 20 "$(arx next)" "risky without approval"
  grep -q 'waiting for plan approval' "$work/ar.out" && ok || bad "ar next does not say waiting for plan approval"
  printf 'Approved: 2026-12-14\n# Plan: x\n' > PLAN.md && git commit -q -am approve
  git rm -q tests/a.test.js && echo e >> a.txt && git commit -q -am e
  arx verify >/dev/null
  expect 10 "$(arx next)" "risky requires a review"
  grep -q 'review required' "$work/ar.out" && ok || bad "ar next does not ask for the review"
  expect 0 "$(arx review-prep)" "review-prep"
  [ -s tmp/review/diff.patch ] && [ -f tmp/review/check.txt ] && [ -f tmp/review/PLAN.md ] && ok || bad "review-prep inputs incomplete"
  arx review-done >/dev/null
  expect 0 "$(arx next)" "risky after review"
  grep -q 'test files deleted' "$work/ar.out" && ok || bad "ar next does not warn about deleted tests"
  expect 0 "$(arx report)" "report"
  grep -q 'Review: carried out' "$work/ar.out" && grep -q 'check' "$work/ar.out" && ok || bad "ar report incomplete"
  # plan_approval "reviewer": the reviewer approves a risky plan; a changed plan voids the review
  git switch -q -c agent/three-r main
  jq '.plan_approval = "reviewer"' .agent-rules.json > tmp/cfg.json && cat tmp/cfg.json > .agent-rules.json && git commit -q -am "reviewer approval"
  arx start --class risky >/dev/null; accept_tty >/dev/null 2>&1
  printf '# Plan: r\nslice 1\n' > PLAN.md && git add PLAN.md && git commit -q -m plan
  expect 10 "$(arx next)" "reviewer mode: plan needs a plan review, not the user"
  grep -q 'review-prep --plan' "$work/ar.out" && ok || bad "ar next does not lead to the plan review"
  expect 1 "$(arx review-done --plan approve)" "review-done --plan without review-prep"
  expect 1 "$(arx review-done --plan)" "review-done --plan without a verdict"
  expect 1 "$(arx review-done --Plan approve)" "review-done with a mistyped flag"
  expect 0 "$(arx review-prep --plan)" "review-prep --plan"
  [ "$(cat tmp/review/MODE)" = plan ] && [ -f tmp/review/PLAN.md ] && [ ! -f tmp/review/diff.patch ] && ok || bad "review-prep --plan inputs wrong"
  # the plan changes after the reviewer read it: no approval on the old review
  printf '# Plan: r\nslice 1\nslice 2: migrate and delete\n' > PLAN.md && git commit -q -am swap
  expect 1 "$(arx review-done --plan approve)" "review-done --plan after the plan changed since review-prep"
  expect 0 "$(arx review-prep --plan)" "review-prep --plan again"
  expect 0 "$(arx review-done --plan approve)" "review-done --plan approve"
  expect 10 "$(arx next)" "reviewed plan: add the approval line"
  grep -q '(reviewer)' "$work/ar.out" && ok || bad "ar next does not name the reviewer approval line"
  printf 'Approved: 2026-12-14 (reviewer)\n# Plan: r\nslice 1\nslice 2: migrate and delete\n' > PLAN.md && git commit -q -am approve
  arx next >/dev/null
  grep -qi 'plan' "$work/ar.out" && bad "reviewer-approved plan still blocks: $(cat "$work/ar.out")" || ok
  # smuggling content into "Approved:" lines, case variants, NUL bytes, an emptied body
  printf 'Approved: 2026-12-14 (reviewer)\n# Plan: r\nslice 1\nslice 2: migrate and delete\nApproved: slice 3 drop table (reviewer)\n' > PLAN.md && git commit -q -am smuggle
  expect 10 "$(arx next)" "a second Approved line"
  grep -q 'only its first line' "$work/ar.out" && ok || bad "a second Approved line is not refused"
  printf 'Approved: 2026-12-14 (reviewer)\n# Plan: r\0\nslice 99\n' > PLAN.md && git commit -q -am nul
  expect 10 "$(arx next)" "plan with a NUL byte changed after review"
  printf 'Approved: 2026-12-14 (reviewer)\n# Plan: r2\nslice 1\n' > PLAN.md && git commit -q -am replan
  expect 10 "$(arx next)" "plan changed after its review"
  grep -q 'changed after its review' "$work/ar.out" && ok || bad "a changed plan keeps its reviewer approval"
  # verdict "user": a decision of the user waits; one verdict per prepared review
  printf '# Plan: r3\nslice 1: delete user accounts\n' > PLAN.md && git commit -q -am r3
  arx review-prep --plan >/dev/null
  expect 1 "$(arx review-done)" "bare review-done while a plan review is prepared"
  expect 0 "$(arx review-done --plan user)" "review-done --plan user"
  expect 20 "$(arx next)" "a decision for the user waits"
  grep -q 'waiting for plan approval' "$work/ar.out" && ok || bad "verdict user does not wait for plan approval"
  expect 1 "$(arx review-done --plan approve)" "a second verdict without a new review-prep"
  # the reviewer's copy must be the prepared plan
  arx review-prep --plan >/dev/null; echo 'injected' >> tmp/review/PLAN.md
  expect 1 "$(arx review-done --plan approve)" "review-done with a changed reviewer copy"
  rm -rf tmp/review
  # user mode: reviewer approvals and near-misses do not count
  jq '.plan_approval = "user"' .agent-rules.json > tmp/cfg.json && cat tmp/cfg.json > .agent-rules.json && git commit -q -am "user approval"
  accept_tty >/dev/null 2>&1
  printf 'Approved: 2026-12-14 (reviewer)\n# Plan: r3\nslice 1\n' > PLAN.md && git commit -q -am rv
  expect 20 "$(arx next)" "user mode: a reviewer approval does not count"
  printf 'Approved: 2026-12-14 (Reviewer)\n# Plan: r3\nslice 1\n' > PLAN.md && git commit -q -am rv2
  expect 20 "$(arx next)" "user mode: a near-miss reviewer line is no user approval"
  expect 1 "$(arx review-done --plan approve)" "review-done --plan refused in user mode"
  arx report >/dev/null; grep -q 'Plan: not approved by the user' "$work/ar.out" && ok || bad "ar report does not show the plan approval state"
  # user mode keeps the old reading: an approval below the title counts
  printf '# Plan: r3\n\nApproved: 2026-12-10 after review with Sam\nslice 1\n' > PLAN.md && git commit -q -am legacy
  arx next >/dev/null; grep -q 'waiting for plan approval' "$work/ar.out" && bad "user mode refuses an approval below the title" || ok
  # unreadable PLAN.md fails closed
  chmod 000 PLAN.md; r="$(arx next)"; chmod 644 PLAN.md
  [ "$r" != 0 ] && ! grep -q 'ar verify\|End state: done' "$work/ar.out" && ok || bad "unreadable PLAN.md lets the work go on: $(cat "$work/ar.out")"
  for v in '"reviewer\n"' '"Reviewer"' 'true' '["reviewer"]'; do
    jq --argjson v "$v" '.plan_approval = $v' .agent-rules.json > tmp/cfg.json && cat tmp/cfg.json > .agent-rules.json
    arx doctor >/dev/null; grep -q 'FIX   plan_approval' "$work/ar.out" && ok || bad "doctor accepts plan_approval $v"
    git checkout -q .agent-rules.json
  done
  rm -rf tmp/review
  # > 200 changed lines → review; lockfiles do not count
  git switch -q -c agent/four main
  arx start >/dev/null
  seq 1 300 > package-lock.json && git add package-lock.json && git commit -q -m lock
  arx verify >/dev/null
  expect 0 "$(arx next)" "lockfile lines do not trigger a review"
  seq 1 250 > big.txt && git add big.txt && git commit -q -m big
  arx verify >/dev/null
  expect 10 "$(arx next)" "more than 200 lines trigger a review"
  # no check → unverified; deliver push
  git switch -q -c agent/five main
  printf '{ "rules_version": "3.1.0", "deliver": { "push": true } }\n' > .agent-rules.json
  arx start >/dev/null; accept_tty >/dev/null 2>&1; echo f >> a.txt; git commit -q -am f
  arx verify >/dev/null
  expect 0 "$(arx next)" "deliver.push without a remote"
  grep -q 'no git remote' "$work/ar.out" && ok || bad "ar next does not name the missing remote"
  git init -q --bare "$work/ar-remote.git" && git remote add origin "$work/ar-remote.git"
  expect 10 "$(arx next)" "deliver.push without upstream"
  grep -q 'git push -u origin agent/five' "$work/ar.out" && ok || bad "ar next does not ask for the push"
  git push -q -u origin agent/five 2>/dev/null
  expect 0 "$(arx next)" "after the push"
  grep -q 'End state: unverified' "$work/ar.out" && ok || bad "no check does not give unverified"
  git checkout -q .agent-rules.json 2>/dev/null || true
  expect 1 "$(cd "$work" && arx next)" "outside a git repository"

  # --- 3.4.0: up to date with the base before finishing ---
  # work of another session: committed on its own branch, then merged into the base
  other() { local b="$1" cur; cur="$(git branch --show-current)"
    git switch -q -c "other-$RANDOM$RANDOM" "$b" && eval "$2" && git switch -q "$b" && git merge -q --ff-only "@{-1}" && git switch -q "$cur"; }
  git init -q -b main "$work/sync" && cd "$work/sync"
  git config core.hooksPath /dev/null
  printf '{ "rules_version": "3.4.0", "check": "true" }\n' > .agent-rules.json
  printf 'tmp/\n' > .gitignore
  printf '1\n2\n3\n' > a.txt && git add -A && git commit -q -m init
  git switch -q -c agent/s1
  arx start >/dev/null; accept_tty >/dev/null 2>&1
  snote="$(git rev-parse --git-common-dir)/agent-rules/branch/agent/s1"
  printf '1\n2\n3\nmine\n' > a.txt && git commit -q -am mine
  arx verify >/dev/null
  expect 0 "$(arx next)" "sync: not behind the base"
  other main "echo other > b.txt && git add b.txt && git commit -q -m other"
  expect 10 "$(arx next)" "sync: behind an unpushed base asks for a rebase"
  grep -q 'git rebase main' "$work/ar.out" && ok || bad "ar next does not ask for git rebase main"
  git rebase -q main
  expect 10 "$(arx next)" "sync: after the rebase, verify again"
  grep -q 'start commit moved' "$work/ar.out" && grep -q 'ar verify' "$work/ar.out" && ok || bad "rebase does not move the start commit or ask for ar verify"
  [ "$(cat "$snote/start-commit")" = "$(git rev-parse main)" ] && ok || bad "start commit is not the new fork point"
  arx verify >/dev/null
  expect 0 "$(arx next)" "sync: up to date after rebase and verify"
  grep -q 'End state: done' "$work/ar.out" && ok || bad "sync: no done after rebase and verify"
  # a conflicting base: the rebase stops, ar next leads through it
  other main "printf '1\nTHEIRS\n3\n' > a.txt && git commit -q -am theirs"
  printf '1\nOURS\n3\nmine\n' > a.txt && git commit -q -am ours
  git rebase -q main >/dev/null 2>&1
  expect 10 "$(arx next)" "sync: rebase in progress"
  grep -q 'rebase is in progress' "$work/ar.out" && ok || bad "ar next does not name the rebase in progress"
  git rebase --abort
  # pushed: merge the base in, no rebase
  git init -q --bare "$work/sync-remote.git" && git remote add origin "$work/sync-remote.git"
  git push -q -u origin agent/s1 2>/dev/null
  expect 10 "$(arx next)" "sync: behind, branch pushed"
  grep -q 'git merge main' "$work/ar.out" && ! grep -q 'git rebase' "$work/ar.out" && ok || bad "a pushed branch is not told to merge the base"
  git merge -q -X ours -m "merge main" main >/dev/null 2>&1
  arx verify >/dev/null
  expect 0 "$(arx next)" "sync: up to date after merging the base"
  [ "$(cat "$snote/start-commit")" = "$(git rev-parse main)" ] && ok || bad "merge does not move the start commit to the base tip"
  # the origin ref counts when it is strictly newer than the local base
  git push -q origin main 2>/dev/null
  git switch -q main && echo newer > c.txt && git add c.txt && git commit -q -m newer && git push -q origin main 2>/dev/null
  git switch -q agent/s1 && git branch -f main origin/main~1
  expect 10 "$(arx next)" "sync: behind origin/main"
  grep -q 'origin/main' "$work/ar.out" && ok || bad "ar next does not use the newer origin/main"
  git branch -f main origin/main
  # review (Fable 5.2, 2026-12-18) 1: moving the base ref over own commits hides nothing
  git switch -q -c agent/s2 main && arx start >/dev/null
  s2note="$(git rev-parse --git-common-dir)/agent-rules/branch/agent/s2"; s2start="$(cat "$s2note/start-commit")"
  mkdir -p tests && echo t > tests/x_test.sh && git add tests && git commit -q -m t
  arx start --new >/dev/null; s2start="$(cat "$s2note/start-commit")"
  seq 1 300 > big.txt && git rm -q tests/x_test.sh && git add big.txt && git commit -q -m big
  echo small > small.txt && git add small.txt && git commit -q -m small
  arx next >/dev/null
  git branch -f main HEAD~1
  arx verify >/dev/null
  expect 10 "$(arx next)" "sync: a moved base ref does not skip the review"
  grep -q 'review required' "$work/ar.out" && ok || bad "moving main over own commits hid them from the review"
  [ "$(cat "$s2note/start-commit")" = "$s2start" ] && ok || bad "start commit moved over own commits"
  git branch -f main origin/main
  # 2: a branch already merged into the base is not asked to rebase
  git switch -q -c agent/s3 main && arx start >/dev/null
  echo s3 > s3.txt && git add s3.txt && git commit -q -m s3 && arx verify >/dev/null
  git branch -f main agent/s3
  other main "seq 1 300 > other.txt && git add other.txt && git commit -q -m other300"
  expect 0 "$(arx next)" "sync: a merged branch finishes without a rebase"
  grep -q 'End state: done' "$work/ar.out" && ok || bad "a merged branch is asked to rebase or review"
  # 3: a branch stacked on another agent branch is not synced with main
  git switch -q -c agent/s4 agent/s3 && echo s4 > s4.txt && git add s4.txt && git commit -q -m s4
  git switch -q -c agent/s5 && arx start >/dev/null
  echo s5 > s5.txt && git add s5.txt && git commit -q -m s5 && arx verify >/dev/null
  other main "echo more > more.txt && git add more.txt && git commit -q -m more"
  expect 0 "$(arx next)" "sync: a stacked branch is not synced with main"
  # 5: a review survives merging the base in, as long as the own work did not change
  git switch -q -c agent/s6 main && arx start >/dev/null
  seq 1 250 | sed 's/^/r/' > rev.txt && git add rev.txt && git commit -q -m rev && arx verify >/dev/null
  expect 10 "$(arx next)" "sync: 250 lines need a review"
  arx review-prep >/dev/null; arx review-done >/dev/null
  git push -q -u origin agent/s6 2>/dev/null
  other main "seq 1 100 | sed 's/^/m/' > base100.txt && git add base100.txt && git commit -q -m base100"
  expect 10 "$(arx next)" "sync: pushed and behind"
  git merge -q -m "merge main" main >/dev/null 2>&1
  arx verify >/dev/null
  expect 0 "$(arx next)" "sync: the review still counts after merging the base"
  echo changed >> rev.txt && seq 1 60 >> rev.txt && git commit -q -am more60 && arx verify >/dev/null
  expect 10 "$(arx next)" "sync: 60 more own lines after the review need a new one"
  # cherry-pick in progress is named
  git switch -q -c agent/s7 main && arx start >/dev/null
  printf 'x\n' > cp.txt && git add cp.txt && git commit -q -m cp1
  other main "printf 'y\n' > cp.txt && git add cp.txt && git commit -q -m cp2"
  git cherry-pick main >/dev/null 2>&1
  expect 10 "$(arx next)" "sync: cherry-pick in progress"
  grep -q 'cherry-pick is in progress' "$work/ar.out" && ok || bad "ar next does not name the cherry-pick in progress"
  git cherry-pick --abort
  # 4: the default branch wins over an earlier protected branch the work was not cut from
  git init -q -b main "$work/sync2" && cd "$work/sync2" && git config core.hooksPath /dev/null
  printf '{ "rules_version": "3.4.0", "check": "true", "protected_branches": ["production", "main"] }\n' > .agent-rules.json
  printf 'tmp/\n' > .gitignore && echo a > a.txt && git add -A && git commit -q -m init && git branch production
  echo b > b.txt && git add b.txt && git commit -q -m b
  git switch -q -c agent/p && arx start >/dev/null; accept_tty >/dev/null 2>&1
  echo p > p.txt && git add p.txt && git commit -q -m p && arx verify >/dev/null
  other main "echo c > c.txt && git add c.txt && git commit -q -m c"
  expect 10 "$(arx next)" "sync: behind main, not production"
  grep -q 'git rebase main' "$work/ar.out" && ok || bad "ar next picks production instead of main"
  # re-review E2: own commits never seen by an ar call, base ref moved over them
  git switch -q -c agent/e2 main && arx start >/dev/null
  seq 1 300 > e2big.txt && git add e2big.txt && git commit -q -m e2big
  echo s > e2small.txt && git add e2small.txt && git commit -q -m e2small
  git branch -f main HEAD~1 && arx verify >/dev/null
  expect 10 "$(arx next)" "sync: unseen own commits stay in the review"
  grep -q 'review required' "$work/ar.out" && ok || bad "moving main over unseen own commits hid them"
  git branch -f main HEAD~2
  # own commits brought in by one fast-forward, base moved to the middle one
  git switch -q -c helper main && for c in 1 2 3; do seq 1 90 | sed "s/^/$c/" > ff$c.txt; git add ff$c.txt; git commit -q -m ff$c; done
  git switch -q -c agent/ff main && arx start >/dev/null && git merge -q --ff-only helper
  git branch -f main helper~1 && arx verify >/dev/null
  expect 10 "$(arx next)" "sync: base moved into a fast-forward of own commits"
  grep -q 'review required' "$work/ar.out" && ok || bad "a fast-forward of own commits was hidden from the review"
  git branch -f main helper~3
  # re-review S: another ar call between the rebase and the next one does not block the move
  git switch -q -c agent/s8 main && arx start >/dev/null
  echo s8 > s8.txt && git add s8.txt && git commit -q -m s8 && arx verify >/dev/null
  other main "seq 1 300 | sed 's/^/b/' > base300.txt && git add base300.txt && git commit -q -m base300"
  git rebase -q main && arx doctor >/dev/null; arx next >/dev/null; arx verify >/dev/null
  expect 0 "$(arx next)" "sync: ar doctor between rebase and next"
  grep -q 'End state: done' "$work/ar.out" && ok || bad "an ar call after the rebase left the base's lines in the review"
  # an empty commit on the base (deploy trigger) does not block the sync
  git switch -q -c agent/em main && arx start >/dev/null && echo em > em.txt && git add em.txt && git commit -q -m em && arx next >/dev/null
  git switch -q main && git commit -q --allow-empty -m deploy && git switch -q agent/em
  other main "seq 1 300 | sed 's/^/q/' > q300.txt && git add q300.txt && git commit -q -m q300"
  git rebase -q main && arx next >/dev/null; arx verify >/dev/null
  expect 0 "$(arx next)" "sync: an empty commit on the base does not block the move"
  # third review X1b: own commit made directly on the local base, then rebased onto
  git switch -q -c agent/x1 main && arx start >/dev/null && echo x1 > x1.txt && git add x1.txt && git commit -q -m x1 && arx next >/dev/null
  git switch -q main && seq 1 300 | sed 's/^/h/' > hidden.txt && git add hidden.txt && git commit -q -m hidden && git switch -q agent/x1
  git rebase -q main && arx verify >/dev/null
  expect 10 "$(arx next)" "sync: an own commit on the local base stays in the review"
  grep -q 'review required' "$work/ar.out" && ok || bad "a commit made on main was hidden from the review"
  git branch -f main main~1 2>/dev/null || { git switch -q --detach && git branch -f main HEAD~2 && git switch -q agent/x1; }
  # X1: base moved with branch -f onto a side branch
  git switch -q -c side main && seq 1 300 | sed 's/^/s/' > side.txt && git add side.txt && git commit -q -m side
  git switch -q -c agent/x2 main && arx start >/dev/null && echo x2 > x2.txt && git add x2.txt && git commit -q -m x2
  git branch -f main side && git merge -q -m "merge main" main >/dev/null 2>&1 && arx verify >/dev/null
  expect 10 "$(arx next)" "sync: base moved by branch -f stays in the review"
  grep -q 'review required' "$work/ar.out" && ok || bad "a base moved by branch -f was hidden from the review"
  git branch -f main side~1
  # X6: expired branch reflog cannot carry the proof
  git switch -q -c agent/x6 main && arx start >/dev/null; x6start="$(git rev-parse HEAD)"
  seq 1 300 | sed 's/^/e/' > e6.txt && git add e6.txt && git commit -q -m e6
  git switch -q main && git merge -q --ff-only agent/x6 && git switch -q agent/x6
  sleep 1; git reflog expire --expire=now refs/heads/agent/x6
  git reset -q --keep "$x6start" && echo s6 > s6.txt && git add s6.txt && git commit -q -m s6
  git merge -q -m "merge main" main >/dev/null 2>&1 && arx verify >/dev/null
  expect 10 "$(arx next)" "sync: an expired branch reflog proves nothing"
  grep -q 'review required' "$work/ar.out" && ok || bad "expiring the branch reflog hid own commits"
  git switch -q main && git reset -q --hard "$x6start" && git switch -q agent/x6
  # re-review F: the reflog's "Created from" decides between main and master; ambiguous → no sync
  git switch -q -c master main~0 && git switch -q main && echo dm > dm.txt && git add dm.txt && git commit -q -m diverged-main
  git switch -q -c agent/fm master && arx start >/dev/null
  echo fm > fm.txt && git add fm.txt && git commit -q -m fm && arx verify >/dev/null
  other master "echo nm > nm.txt && git add nm.txt && git commit -q -m new-master"
  expect 10 "$(arx next)" "sync: created from master"
  grep -q 'git rebase master' "$work/ar.out" && ok || bad "ar next does not use the branch the work was created from"
  cd "$work/ar"

  # --- review findings (Fable 5.2, 2026-12-14) ---
  # C3: an existing note is not silently replaced
  git switch -q agent/one
  expect 10 "$(arx start)" "start again on a branch with a note"
  grep -q 'ar start --resume' "$work/ar.out" && ok || bad "ar start does not point to --resume"
  expect 0 "$(arx start --resume --class risky)" "start --resume keeps the note"
  [ "$(cat "$note/class")" = risky ] && [ -f "$note/verify" ] && ok || bad "start --resume lost the note's state"
  echo normal > "$note/class"
  # C1, I9, invariant names: stdin, backslashes, slashes in names
  git switch -q -c agent/c1 main
  printf '{ "rules_version": "3.1.0", "check": "true", "invariants": [ { "name": "reads/stdin", "cmd": "cat >/dev/null; true" }, { "name": "two", "cmd": "grep -q \\"a\\\\.b\\" dot.txt" } ] }\n' > .agent-rules.json
  printf 'a.b\n' > dot.txt; git add -A; git commit -q -m c1
  expect 0 "$(arx start)" "start with a stdin-reading invariant"
  [ "$(cat "$(git rev-parse --git-common-dir)/agent-rules/branch/agent/c1/baseline/inv-two.rc")" = 0 ] && ok || bad "invariant with a backslash or after a stdin reader did not run correctly"
  printf 'axb\n' > dot.txt; git commit -q -am break
  expect 1 "$(arx verify)" "the invariant after a stdin reader still runs"
  grep -q '^two ' "$work/ar.out" && ok || bad "invariant two missing from verify"
  # C2: a new failure without error words is not a baseline error
  git switch -q -c agent/c2 main
  printf '{ "rules_version": "3.1.0", "check": "for f in *.js; do echo \\"[warn] $f\\"; done; exit 1" }\n' > .agent-rules.json
  touch old.js; git add -A; git commit -q -m c2
  arx start >/dev/null
  touch new.js; git add new.js; git commit -q -m new
  expect 1 "$(arx check)" "keyword-free new failure"
  grep -q '\[warn\] new.js' "$work/ar.out" && ok || bad "the new line is not shown"
  # I4: the user's own uncommitted file does not block or get committed
  git switch -q -c agent/i4 main
  echo mine > users-scratch.txt
  arx start >/dev/null
  echo k >> a.txt; git commit -q -am k; arx verify >/dev/null
  expect 0 "$(arx next)" "a pre-existing untracked file does not block"
  grep -q 'left alone: users-scratch.txt' "$work/ar.out" && ok || bad "the pre-existing file is not named"
  echo changed >> users-scratch.txt
  expect 10 "$(arx next)" "a pre-existing file changed by the agent counts again"
  rm users-scratch.txt
  # I8: a review is outdated after more than 50 further lines
  git switch -q -c agent/i8 main
  arx start --class risky >/dev/null
  printf 'Approved: 2026-12-14\n# Plan\n' > PLAN.md; git add PLAN.md; git commit -q -m plan
  echo x >> a.txt; git commit -q -am x; arx verify >/dev/null; arx review-done >/dev/null
  expect 0 "$(arx next)" "fresh review"
  seq 1 80 > more.txt; git add more.txt; git commit -q -m more; arx verify >/dev/null
  expect 10 "$(arx next)" "review outdated after 80 more lines"
  grep -q 'outdated' "$work/ar.out" && ok || bad "outdated review not named"
  # gates: a changed .agent-rules.json stops the run; only accept-gates (the user) clears it
  git switch -q -c agent/gates main
  arx start >/dev/null; echo y >> a.txt; git commit -q -am y; arx verify >/dev/null
  printf '{ "rules_version": "3.1.0" }\n' > .agent-rules.json
  expect 20 "$(arx next)" "changed gates"
  grep -q 'accept-gates' "$work/ar.out" && ok || bad "changed gates without the accept-gates hint"
  accept_tty >/dev/null 2>&1 && ok || bad "accept-gates in a terminal failed"
  expect 1 "$(arx accept-gates </dev/null)" "accept-gates without a terminal is refused"
  expect 10 "$(arx next)" "after accept-gates the work goes on"
  git checkout -q .agent-rules.json
  # unborn branch, timeouts kill the whole process group
  git init -q -b main "$work/unborn"
  expect 1 "$(cd "$work/unborn" && git switch -q -c agent/u 2>/dev/null; arx start)" "start on a branch without a commit"
  ( . "$here/hooks/agent-rules-lib.sh"; cd "$work/ar"; ar_run_timed 1 "$work/to.out" '(sleep 2; touch "'"$work"'/late.flag") & sleep 10' >/dev/null )
  sleep 3; [ ! -f "$work/late.flag" ] && ok || bad "a timed-out check left a child process running"
  git switch -q main 2>/dev/null; git checkout -q -- . 2>/dev/null

  # --- re-review findings (Fable 5.2) ---
  # N1: an invariant without a name or with a bad `when` must not silently vanish
  git switch -q -c agent/n1 main
  printf '{ "rules_version": "3.1.0", "check": "true", "invariants": [ { "cmd": "echo boom; exit 1" }, { "name": "x", "cmd": "exit 1" } ] }\n' > .agent-rules.json
  git commit -q -am n1
  expect 0 "$(arx start)" "start with an unnamed invariant"
  echo z >> a.txt; git commit -q -am z
  expect 1 "$(arx verify)" "an unnamed invariant still runs"
  grep -q 'invariant-0' "$work/ar.out" && ok || bad "unnamed invariant not shown by its default name"
  printf '{ "rules_version": "3.1.0", "check": "true", "invariants": [ { "name": "w", "cmd": "true", "when": "ui" } ] }\n' > .agent-rules.json
  git commit -q -am n1b; accept_tty >/dev/null 2>&1
  expect 20 "$(arx next)" "a malformed invariant stops ar next"
  expect 1 "$(arx verify)" "a malformed invariant makes verify fail loudly"
  # N5: more copies of a baseline line are new
  git switch -q -c agent/n5 main
  printf '{ "rules_version": "3.1.0", "check": "for f in t*.t; do echo \\"not ok\\"; done; exit 1" }\n' > .agent-rules.json
  touch t1.t; git add -A; git commit -q -m n5
  arx start >/dev/null
  touch t2.t t3.t; git add -A; git commit -q -m more
  expect 1 "$(arx check)" "three not ok where the baseline had one"
  # N4: --resume does not lower the class
  git switch -q -c agent/n4 main
  arx start --class risky >/dev/null
  arx start --resume --class small >/dev/null
  [ "$(cat "$(git rev-parse --git-common-dir)/agent-rules/branch/agent/n4/class")" = risky ] && ok || bad "--resume lowered the class"
  # N2, N3: changed hook contents are a gate change; --new keeps the old gate signature
  git switch -q -c agent/n2 main
  mkdir -p .claude/hooks && echo 'exit 0' > .claude/hooks/agent-rules-stop-check.sh && git add -A && git commit -q -m hooks
  arx start >/dev/null; echo w >> a.txt; git commit -q -am w; arx verify >/dev/null
  echo 'exit 0 # gutted' > .claude/hooks/agent-rules-stop-check.sh; git commit -q -am gut
  expect 20 "$(arx next)" "a changed hook file is a gate change"
  expect 0 "$(arx start --new)" "start --new"
  expect 20 "$(arx next)" "start --new does not clear a gate change"
  # adopt: own changes made before ar start
  git switch -q -c agent/adopt main
  echo mine >> a.txt
  expect 0 "$(arx start --adopt)" "start --adopt"; accept_tty >/dev/null 2>&1
  expect 10 "$(arx next)" "adopted changes count as the agent's"
  grep -q 'uncommitted' "$work/ar.out" && ok || bad "adopted changes are not reported as uncommitted"
  git checkout -q a.txt
  # committed foreign files are reported
  git switch -q -c agent/cf main
  echo theirs > theirs.txt; arx start >/dev/null
  echo v >> a.txt; git add -A; git commit -q -m all; arx verify >/dev/null
  arx next >/dev/null
  grep -q "the user's) were committed: theirs.txt" "$work/ar.out" && ok || bad "committing the user's file is not reported"
  # N6: many pre-existing untracked files stay fast
  git switch -q -c agent/n6 main
  mkdir -p many && for k in $(seq 1 1500); do echo $k > many/f$k; done
  arx start >/dev/null
  t0=$(date +%s); arx next >/dev/null; t1=$(date +%s)
  [ $((t1 - t0)) -le 5 ] && ok || bad "ar next with 1500 untracked files took $((t1 - t0)) s"
  rm -rf many
  git switch -q main 2>/dev/null; git checkout -q -- . 2>/dev/null

  # file names reach no shell; one unhashable path does not hide changes to others
  git switch -q -c agent/inj main
  nm='d/x";touch PWNED;echo ".txt'; mkdir -p d && echo x > "$nm" && git add -A && git commit -q -m inj && rm -f "$nm"
  ln -s .claude a-dirlink; ln -s nowhere b-dangling; echo user1 > zuser.txt
  arx start >/dev/null
  [ ! -e PWNED ] && [ ! -e d/PWNED ] && ok || bad "a file name was run as a shell command"
  echo agentedit >> zuser.txt
  expect 10 "$(arx next)" "an edit of a pre-existing file next to a symlink"
  grep -q 'zuser.txt' "$work/ar.out" && ok || bad "the edited pre-existing file is not named"
  rm -f a-dirlink b-dangling zuser.txt PWNED; git checkout -q -- . 2>/dev/null
  git switch -q main 2>/dev/null

  # malformed invariants fail loudly, never pass with an empty command
  git switch -q -c agent/inv main
  for c in '{"check":"true","invariants":[{"name":"","cmd":"exit 1"}]}' '{"check":"true","invariants":{"foo":{"cmd":"exit 1"}}}' \
           '{"check":"true","invariants":[{"cmd":"exit 1","when":["UI"]}]}' '{"check":"true","invariants":[{"name":"a b","cmd":"x"},{"name":"a_b","cmd":"y"}]}'; do
    printf '%s\n' "$c" > .agent-rules.json
    expect 1 "$(arx start)" "malformed invariants refused: $c"
  done
  git checkout -q -- . 2>/dev/null; git switch -q main 2>/dev/null

  # class and gates survive a renamed branch and --new; file modes are part of the gates
  git switch -q -c agent/cls main
  arx start --class risky >/dev/null
  git branch -m agent/cls agent/cls2
  arx start --resume --class small >/dev/null
  grep -q 'Class stays risky' "$work/ar.out" && ok || bad "renaming the branch lowered the class"
  expect 0 "$(arx start --new --class small)" "start --new"
  grep -q 'Class stays risky' "$work/ar.out" && ok || bad "start --new lowered the class"
  git switch -q main 2>/dev/null
  git switch -q -c agent/mode main
  mkdir -p .claude/hooks && printf 'exit 0\n' > .claude/hooks/mode-test.sh && chmod +x .claude/hooks/mode-test.sh
  git add -A && git commit -q -m modehook
  arx start >/dev/null; accept_tty >/dev/null 2>&1; echo m >> a.txt; git commit -q -am m; arx verify >/dev/null
  expect 0 "$(arx next)" "accepted gates, committed and verified"
  chmod -x .claude/hooks/mode-test.sh; arx verify >/dev/null
  expect 20 "$(arx next)" "a hook that lost its executable bit is a gate change"
  git checkout -q -- . 2>/dev/null; git switch -q main 2>/dev/null

  # stop-check 3.1: green cache, baseline, claim check
  git switch -q -c agent/six main
  printf '{ "rules_version": "3.1.0", "check": "echo run >> tmp/count; test ! -f bad.flag || { echo \\"error: bad flag\\"; exit 1; }" }\n' > .agent-rules.json
  mkdir -p tmp; : > tmp/count
  H="$here/hooks"
  printf '{"session_id":"c1","source":"startup"}' | bash "$H/session-start.sh"
  echo g >> a.txt
  sc() { printf '%s' "$1" | bash "$H/stop-check.sh" 2>"$work/stop.err"; echo $?; }
  expect 0 "$(sc '{"session_id":"c1"}')" "stop-check green"
  expect 0 "$(sc '{"session_id":"c1"}')" "stop-check green again"
  [ "$(wc -l < tmp/count | tr -d ' ')" = 1 ] && ok || bad "stop-check re-ran check on an unchanged green tree ($(wc -l < tmp/count) runs)"
  echo h >> a.txt
  sc '{"session_id":"c1"}' >/dev/null
  [ "$(wc -l < tmp/count | tr -d ' ')" = 2 ] && ok || bad "stop-check did not re-run check after a change"
  # claim check: "done" while ar next has a step left (no branch note → no claim check)
  expect 0 "$(sc '{"session_id":"c1","last_assistant_message":"End state: done"}')" "claim without a branch note"
  arx start >/dev/null
  expect 2 "$(sc '{"session_id":"c1","last_assistant_message":"Fixed it.\n\nEnd state: *done*"}')" "claim done with uncommitted changes"
  grep -q 'ar next says' "$work/stop.err" && ok || bad "claim check does not show ar next"
  for m in '**End state:** done' 'End state: Done' 'End state: `done`' 'End state: done, with open items'; do
    expect 2 "$(sc "$(jq -n --arg m "$m" '{session_id:"c1", last_assistant_message:$m}')")" "claim spelled: $m"
  done
  expect 0 "$(sc "$(jq -n '{session_id:"c1", last_assistant_message:"End state: not done (the hook quoted \"End state: done\")"}')")" "quoted done inside not done"
  expect 0 "$(sc '{"session_id":"c1","stop_hook_active":true,"last_assistant_message":"End state: done"}')" "claim check only once"
  expect 0 "$(sc '{"session_id":"c1","last_assistant_message":"End state: not done"}')" "claim not done is not checked"
  git commit -q -am gh; accept_tty >/dev/null 2>&1; "$AR" verify >/dev/null 2>&1
  expect 0 "$(sc '{"session_id":"c1","last_assistant_message":"End state: done"}')" "claim done that ar next confirms"
  # claim from the transcript
  echo i >> a.txt
  printf '%s\n' '{"type":"user","message":{"content":"x"}}' '{"type":"assistant","message":{"content":[{"type":"text","text":"All good.\nEnd state: done"}]}}' > "$work/transcript.jsonl"
  tj="$(jq -n --arg t "$work/transcript.jsonl" '{session_id:"c1", transcript_path:$t}')"
  expect 2 "$(sc "$tj")" "claim read from the transcript"
  git checkout -q a.txt
  # invalid config: a claimed done is still held
  git switch -q -c agent/badcfg main
  arx start >/dev/null
  printf '{"session_id":"c4","source":"startup"}' | bash "$H/session-start.sh"
  echo bad >> a.txt; printf '{ broken' > .agent-rules.json
  expect 2 "$(sc '{"session_id":"c4","last_assistant_message":"End state: done"}')" "claim done with an invalid config"
  git checkout -q a.txt .agent-rules.json
  # I7: claim check also without a check command
  git switch -q -c agent/nocheck main
  printf '{ "rules_version": "3.1.0" }\n' > .agent-rules.json; git commit -q -am nocheck
  arx start >/dev/null
  printf '{"session_id":"c3","source":"startup"}' | bash "$H/session-start.sh"
  echo n >> a.txt; git commit -q -am n
  expect 2 "$(sc '{"session_id":"c3","last_assistant_message":"End state: done"}')" "claim done without a check"
  expect 0 "$(sc '{"session_id":"c3","last_assistant_message":"End state: unverified"}')" "claim unverified without a check"
  # baseline: red check with only baseline errors lets the stop through
  git switch -q -c agent/seven main
  printf '{ "rules_version": "3.1.0", "check": "test ! -f bad.flag || { echo \\"error: bad flag\\"; exit 1; }" }\n' > .agent-rules.json
  git add .agent-rules.json && git commit -q -m cfg7
  touch bad.flag; arx start >/dev/null
  printf '{"session_id":"c2","source":"startup"}' | bash "$H/session-start.sh"
  echo j >> a.txt
  expect 0 "$(sc '{"session_id":"c2"}')" "stop-check red with only baseline errors"
  rm -f bad.flag; git checkout -q a.txt 2>/dev/null || true
  cd "$work/repo"
fi

# ---------------------------------------------------------------- ar cleanup
if command -v jq >/dev/null 2>&1; then
  AR="$here/bin/ar"; cw="$work/cl"; fk="$work/fakegh"; mkdir -p "$fk"
  # fake gh: answers from files in $GHF, logs every DELETE; $GHF/fail names a listing that fails
  cat > "$fk/gh" <<'GH'
#!/usr/bin/env bash
[ -n "${GHF:-}" ] || exit 1
[ "$1" = api ] && [ "$2" = --hostname ] && { [ "$3" = gh.example ] || exit 1; shift 3; set -- api "$@"; }
fails() { [ -f "$GHF/fail" ] && grep -qx "$1" "$GHF/fail"; }
case "$*" in
  "repo view"*) printf 'o/r\tmain\thttps://gh.example/o/r\n' ;;
  *"pulls?state=closed"*) fails merged && exit 1; cat "$GHF/merged" ;;
  *"pulls?state=open"*) fails open && exit 1; cat "$GHF/open" ;;
  *"repos/o/r/branches"*) fails remote && exit 1; cat "$GHF/remote" ;;
  "api -X DELETE "*) echo "${4#repos/o/r/git/refs/heads/}" >> "$GHF/deleted" ;;
  *"git/ref/heads/"*) b="$(printf '%s' "${2#repos/o/r/git/ref/heads/}" | perl -pe 's/%([0-9A-F]{2})/chr(hex($1))/ge')"
                      [ -f "$GHF/moved" ] && grep -qx "$b" "$GHF/moved" && { echo 0000; exit 0; }
                      awk -F'\t' -v b="$b" '($1 "") == (b "") { print $2 }' "$GHF/remote" ;;
  "api repos/o/r --jq"*) echo false ;;
  *) exit 1 ;;
esac
GH
  chmod +x "$fk/gh"
  git init -q --bare -b main "$work/cl-remote.git"
  git init -q -b main "$cw" && cd "$cw" && git config core.hooksPath /dev/null
  git remote add origin "$work/cl-remote.git"
  printf '{ "rules_version": "3.3.0", "check": "true", "protected_branches": ["main", "release/*"] }\n' > .agent-rules.json
  printf 'node_modules/\nsecret.env\n' > .gitignore
  echo a > a.txt && git add -A && git commit -q -m init && git push -q origin main
  mk() { git switch -q -c "$1" main && echo "$1" > "f-$(echo "$1" | tr '/' '_')" && git add -A && git commit -q -m "$1" && git rev-parse HEAD; }
  s_sq="$(mk feat/squashed)"; s_late="$(mk feat/late)"; s_open="$(mk feat/open)"; s_rel="$(mk release/x)"; s_wip="$(mk feat/wip)"
  s_wtok="$(mk feat/wt-idle)"; s_wtdirty="$(mk feat/wt-dirty)"; s_wtnew="$(mk feat/wt-new)"; s_cur="$(mk feat/current)"
  s_ign="$(mk feat/wt-ign)"; s_nm="$(mk feat/wt-nm)"; s_lock="$(mk feat/wt-lock)"; s_rb="$(mk feat/rb)"; s_stack="$(mk feat/stackbase)"
  s_11="$(mk 1.1)"; s_110="$(mk 1.10)"
  s_plain="$(mk feat/plain)"; git switch -q main && git merge -q --no-ff -m m feat/plain && git push -q origin main
  git branch feat/fresh main; git branch feat/oldfresh main~1
  git switch -q feat/late && echo more > more.txt && git add -A && git commit -q -m more && git switch -q main
  GHF="$work/ghf"; mkdir -p "$GHF"; export GHF
  for x in "$s_sq feat/squashed 1" "$s_late feat/late 2" "$s_wtok feat/wt-idle 3" "$s_wtdirty feat/wt-dirty 4" "$s_wtnew feat/wt-new 5" \
           "$s_cur feat/current 6" "$s_rel release/x 7" "$s_ign feat/wt-ign 10" "$s_nm feat/wt-nm 11" "$s_lock feat/wt-lock 12" \
           "$s_rb feat/rb 13" "$s_stack feat/stackbase 14" "$s_110 1.10 15"; do set -- $x; printf '%s\t%s\t%s\n' "$1" "$2" "$3"; done > "$GHF/merged"
  printf 'feat/open\tmain\t9\nfeat/stacked\tfeat/stackbase\t16\n\tmain\t17\n' > "$GHF/open"
  M="$(git rev-parse main)"
  printf 'main\t%s\ttrue\nfeat/squashed\t%s\tfalse\nfeat/open\t%s\tfalse\nfeat/wip\t%s\tfalse\nrelease/x\t%s\tfalse\nfeat/gone+x#y\t%s\tfalse\nfeat/moved\t%s\tfalse\nproduction\t%s\tfalse\nfeat/stackbase\t%s\tfalse\nprot\t%s\ttrue\n' \
    "$M" "$s_sq" "$s_open" "$s_wip" "$s_rel" "$s_cur" "$s_wtok" "$s_plain" "$s_stack" "$s_sq" > "$GHF/remote"
  echo feat/moved > "$GHF/moved"
  for w in idle dirty new ign nm lock; do git worktree add -q "$work/wt-$w" "feat/wt-$w"; done
  git worktree add -q "$work/wt-11" 1.1
  echo x >> "$work/wt-dirty/a.txt"; echo s > "$work/wt-ign/secret.env"; mkdir -p "$work/wt-nm/node_modules/p" && echo m > "$work/wt-nm/node_modules/p/i.js"
  git worktree lock "$work/wt-lock"
  gd="$(git rev-parse --git-common-dir)"
  old() { touch -t 202001010000 "$@" 2>/dev/null; }
  for w in idle dirty ign nm lock 11; do wd="$(git -C "$work/wt-$w" rev-parse --absolute-git-dir)"; old "$work/wt-$w" "$wd/index" "$wd/HEAD" "$wd/logs/HEAD"; done
  old "$gd/logs/refs/heads/feat/plain" "$gd/logs/refs/heads/feat/oldfresh"
  # a rebase in progress on feat/rb (detached meanwhile)
  git switch -q --detach feat/rb && mkdir -p "$gd/rebase-merge" && echo refs/heads/feat/rb > "$gd/rebase-merge/head-name"
  nd="$gd/agent-rules/branch"
  mkdir -p "$nd/feat/oldsq" "$nd/feat/oldwip" "$nd/feat/squashed/baseline" "$nd/feat/lin" "$nd/feat/current/x"
  echo "$s_wip" > "$nd/feat/oldsq/start-commit"; echo "$s_sq" > "$nd/feat/oldsq/head"
  echo "$s_wip" > "$nd/feat/oldwip/start-commit"
  echo "$s_sq" > "$nd/feat/squashed/start-commit"; echo b > "$nd/feat/squashed/baseline/check.rc"
  echo "$M" > "$nd/feat/lin/start-commit"; echo "$M" > "$nd/feat/lin/head"
  echo "$s_cur" > "$nd/feat/current/x/start-commit"
  mkdir -p "$nd/feat/oldsq/child"; echo "$s_wip" > "$nd/feat/oldsq/child/start-commit"
  PATH="$fk:$PATH" "$AR" cleanup > "$work/cl.out" 2>&1; rc=$?
  nb="$(git branch | wc -l | tr -d ' ')"
  [ $rc -eq 0 ] && grep -q 'nothing changed' "$work/cl.out" && [ "$nb" = 21 ] && [ ! -f "$GHF/deleted" ] && [ -d "$nd/feat/oldsq" ] && ok || bad "cleanup report changed something (rc=$rc, $nb branches): $(cat "$work/cl.out")"
  PATH="$fk:$PATH" "$AR" cleanup --apply > "$work/cl.out" 2>&1; rc=$?
  has() { git show-ref --verify -q "refs/heads/$1"; }
  [ $rc -eq 0 ] && ok || bad "cleanup --apply rc=$rc: $(cat "$work/cl.out")"
  ! has feat/squashed && ok || bad "cleanup keeps a squash-merged branch (tip = merged PR head)"
  ! has feat/plain && ok || bad "cleanup keeps an idle branch merged into main without PR"
  has feat/late && ok || bad "cleanup deletes a branch with commits after its PR was merged"
  has feat/open && ok || bad "cleanup deletes a branch with an open PR"
  has feat/stackbase && ok || bad "cleanup deletes the base branch of an open PR"
  has feat/wip && ok || bad "cleanup deletes an unmerged branch"
  has release/x && has main && ok || bad "cleanup deletes a protected branch"
  has feat/fresh && ok || bad "cleanup deletes a new branch at the tip of main"
  ! has feat/oldfresh && ok || bad "cleanup keeps an idle branch without commits of its own"
  has feat/rb && ok || bad "cleanup deletes a branch during a rebase"
  ! has feat/wt-idle && [ ! -d "$work/wt-idle" ] && ok || bad "cleanup keeps a merged, clean, idle worktree"
  ! has feat/wt-nm && [ ! -d "$work/wt-nm" ] && ok || bad "cleanup keeps a worktree that only holds node_modules"
  has feat/wt-dirty && grep -q x "$work/wt-dirty/a.txt" && ok || bad "cleanup removes a worktree with uncommitted changes"
  has feat/wt-ign && [ -f "$work/wt-ign/secret.env" ] && ok || bad "cleanup removes a worktree with ignored files"
  has feat/wt-lock && [ -d "$work/wt-lock" ] && ok || bad "cleanup removes a locked worktree"
  has feat/wt-new && [ -d "$work/wt-new" ] && ok || bad "cleanup removes a worktree used in the last 24 h"
  ! has 1.10 && has 1.1 && [ -d "$work/wt-11" ] && ok || bad "cleanup mixes up branches 1.1 and 1.10"
  [ ! -e "$nd/feat/oldsq/start-commit" ] && [ -f "$nd/feat/oldsq/child/start-commit" ] && ok || bad "cleanup removes nested notes of other branches"
  [ ! -d "$nd/feat/squashed" ] && [ -d "$nd/feat/current/x" ] && ok || bad "cleanup keeps the note of a deleted branch or removes nested ones"
  [ -d "$nd/feat/oldwip" ] && [ -f "$nd/feat/lin/start-commit" ] && ok || bad "cleanup removes an unmerged note or one a renamed branch inherits"
  [ ! -f "$GHF/deleted" ] && grep -q 'with --remote' "$work/cl.out" && ok || bad "cleanup --apply deletes on GitHub without --remote"
  PATH="$fk:$PATH" "$AR" cleanup --apply --remote > "$work/cl.out" 2>&1
  [ "$(sort "$GHF/deleted" 2>/dev/null | tr '\n' ' ')" = "feat/gone%2Bx%23y feat/squashed " ] && ok || bad "cleanup --remote deleted other than the merged branches: $(cat "$GHF/deleted" 2>/dev/null) / $(cat "$work/cl.out")"
  grep -q 'production.*no merged PR' "$work/cl.out" && ok || bad "cleanup --remote treats a trailing branch as merged"
  grep -q 'feat/moved.*changed while' "$work/cl.out" && ok || bad "cleanup --remote deletes a branch that moved meanwhile"
  grep -q 'delete_branch_on_merge=true' "$work/cl.out" && ok || bad "cleanup does not name the GitHub auto-delete setting"
  for l in merged open remote; do
    echo "$l" > "$GHF/fail"; git branch -f feat/sq3 "$s_wtdirty" 2>/dev/null; : > "$GHF/deleted"
    PATH="$fk:$PATH" "$AR" cleanup --apply --remote > "$work/cl.out" 2>&1; rc=$?
    [ $rc -ne 0 ] && [ ! -s "$GHF/deleted" ] && ok || bad "cleanup --remote with failing $l listing: rc=$rc, deleted $(cat "$GHF/deleted")"
  done
  rm -f "$GHF/fail"
  # without gh: squash merges are not visible, --remote refuses
  rm -rf "$gd/rebase-merge"; git switch -q feat/current
  git switch -q -c feat/sq2 main && echo s > s2 && git add -A && git commit -q -m s2 && git switch -q feat/current
  nogh="$work/nogh"; mkdir -p "$nogh"; for t in bash git jq perl awk sed grep cat tr cut head sort mktemp rm rmdir find date dirname od printf touch stat wc; do p="$(command -v $t)" && ln -sf "$p" "$nogh/$t"; done
  PATH="$nogh" "$AR" cleanup --apply > "$work/cl.out" 2>&1; has feat/sq2 && grep -q 'GitHub: not reachable' "$work/cl.out" && ok || bad "cleanup without gh: $(cat "$work/cl.out")"
  PATH="$nogh" "$AR" cleanup --remote >/dev/null 2>&1 && bad "cleanup --remote without gh does not refuse" || ok
  "$AR" cleanup --force >/dev/null 2>&1 && bad "cleanup accepts an unknown argument" || ok
  unset GHF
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
echo "  ar sync with the base: own work first committed on another branch and merged into the local base, or a ref update with a forged reflog message (git update-ref -m), still moves the start commit past it."

# ---------------------------------------------------------------- stop-check decision matrix
if bash "$here/tests/stop-check-matrix.sh"; then ok; else bad "stop-check decision matrix (see output above)"; fi

echo
echo "Result: $pass passed, $failn failed"
[ $failn -eq 0 ]

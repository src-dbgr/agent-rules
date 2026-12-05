#!/usr/bin/env bash
# agent-rules v3 — Tests für git-Hooks, guard-git.sh und install.sh
#
#   bash v3/tests/run.sh
#
# Läuft in Wegwerf-Repositories unter $TMPDIR. Exit 0 = alle Fälle wie erwartet.
# „Bekannte Lücken“ am Ende sind dokumentierte Umgehungen, die bewusst NICHT erkannt werden.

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

# ---------------------------------------------------------------- Fixture: Remote + Clone
git init -q --bare -b main "$work/remote.git"
git init -q -b main "$work/repo"
cd "$work/repo"
git remote add origin "$work/remote.git"
echo a > a.txt && git add a.txt && git commit -q -m init
git push -q origin main                       # vor der Installation, also ungeprüft
out="$(bash "$here/install.sh" "$work/repo" 2>&1)"; rc=$?
{ [ $rc -eq 0 ] || [ $rc -eq 3 ]; } && ok || bad "install.sh rc=$rc: $out"

# ---------------------------------------------------------------- install.sh
[ "$(git config --get core.hooksPath)" = ".githooks" ] && ok || bad "core.hooksPath nicht gesetzt"
[ -x .githooks/pre-push ] && [ -x .githooks/pre-commit ] && ok || bad "git-Hooks fehlen"
[ -x .claude/hooks/agent-rules-guard-git.sh ] && ok || bad "guard-git.sh fehlt"
if command -v jq >/dev/null 2>&1; then
  bash "$here/install.sh" "$work/repo" >/dev/null 2>&1
  n="$(jq '[.hooks.PreToolUse[].hooks[] | select(.command | test("agent-rules-guard-git"))] | length' .claude/settings.json)"
  [ "$n" = "1" ] && ok || bad "PreToolUse-Eintrag nicht genau einmal (n=$n)"
fi
grep -qxF 'tmp/' .gitignore && ok || bad "tmp/ nicht in .gitignore"
git add .gitignore .agent-rules.json .claude .githooks AGENTS.md >/dev/null 2>&1

git init -q -b main "$work/husky" && git -C "$work/husky" config core.hooksPath .husky
bash "$here/install.sh" "$work/husky" >/dev/null 2>&1 && bad "install überschreibt fremdes core.hooksPath" || ok

# Kern, Agent, Skills, weitere Hooks
[ "$(grep -c 'agent-rules:core:begin' AGENTS.md)" = "1" ] && ok || bad "Kernblock nicht genau einmal in AGENTS.md (nach zwei Installationen)"
grep -q '## End states' AGENTS.md && ok || bad "Kerntext fehlt in AGENTS.md"
[ -f .claude/agents/reviewer.md ] && grep -q '^tools: Read, Grep, Glob$' .claude/agents/reviewer.md && ok || bad "reviewer.md fehlt oder hat andere Werkzeuge"
for s in plan-and-slice testing deliver long-task; do
  head -3 ".claude/skills/$s/SKILL.md" 2>/dev/null | grep -q "^name: $s$" && ok || bad "Skill $s fehlt oder ohne name"
done
if command -v jq >/dev/null 2>&1; then
  jq -e '[.hooks.SessionStart[] | select(.matcher=="startup") | .hooks[] | select(.command|test("session-start"))] | length == 1' .claude/settings.json >/dev/null && ok || bad "SessionStart(startup) nicht genau einmal"
  jq -e '[.hooks.Stop[].hooks[] | select(.command|test("stop-check")) | .timeout] | length == 1 and .[0] >= 300' .claude/settings.json >/dev/null && ok || bad "Stop-Hook fehlt oder ohne Timeout"
fi
git init -q -b main "$work/withclaude" && printf '# Projekt\n' > "$work/withclaude/CLAUDE.md"
bash "$here/install.sh" "$work/withclaude" >/dev/null 2>&1
[ "$(head -1 "$work/withclaude/CLAUDE.md")" = "@AGENTS.md" ] && ok || bad "CLAUDE.md importiert AGENTS.md nicht"
git init -q -b main "$work/v2proj" && printf 'Lies .agent-rules/AGENTS.md (Gesetzbuch v2)\n' > "$work/v2proj/AGENTS.md"
bash "$here/install.sh" "$work/v2proj" 2>&1 | grep -q 'Warning: AGENTS.md still contains v2' && ok || bad "keine Warnung bei v2-Anweisungen"
git init -q -b main "$work/hooksonly" && bash "$here/install.sh" "$work/hooksonly" --hooks-only >/dev/null 2>&1
[ ! -f "$work/hooksonly/AGENTS.md" ] && [ -x "$work/hooksonly/.githooks/pre-push" ] && ok || bad "--hooks-only schreibt Kern oder keine Hooks"

# ---------------------------------------------------------------- pre-commit
if command -v gitleaks >/dev/null 2>&1; then
  git commit -q -m "setup" >/dev/null 2>&1 && ok || bad "sauberer Commit wurde blockiert"
  tok="ghp_$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 36)"
  printf 'token = "%s"\n' "$tok" > leak.txt && git add leak.txt
  git commit -q -m leak >/dev/null 2>&1 && bad "Commit mit Geheimnis ging durch" || ok
  git rm -q --cached leak.txt && rm leak.txt
else
  echo "Hinweis: gitleaks fehlt — Geheimnis-Fälle übersprungen (nicht bestanden)."; failn=$((failn+1))
fi
nogl="$work/nogl"; mkdir -p "$nogl"; ln -s "$(command -v git)" "$nogl/git"
for t in bash cat grep sed tr; do ln -s "$(command -v $t)" "$nogl/$t"; done
echo b > b.txt && git add b.txt
PATH="$nogl" bash .githooks/pre-commit >/dev/null 2>&1 && bad "pre-commit ohne gitleaks ließ durch" || ok
git commit -q -m b >/dev/null 2>&1 || git commit -q --no-verify -m b

# ---------------------------------------------------------------- pre-push
git checkout -q -b agent/x
echo c > c.txt && git add c.txt && git commit -q --no-verify -m c
git push -q origin agent/x >/dev/null 2>&1 && ok || bad "erster Push eines neuen Branches blockiert"
echo d > d.txt && git add d.txt && git commit -q --no-verify -m d
git push -q origin agent/x >/dev/null 2>&1 && ok || bad "Fast-Forward-Push blockiert"
git commit -q --no-verify --amend -m d2
git push -q -f origin agent/x >/dev/null 2>&1 && bad "Force-Push ging durch" || ok
git push -q origin :agent/x >/dev/null 2>&1 && bad "Löschen des Remote-Branches ging durch" || ok
git push -q origin agent/x:main >/dev/null 2>&1 && bad "Push auf main ging durch" || ok
printf '{ "protected_branches": ["main", "release/*"] }\n' > .agent-rules.json
git push -q origin HEAD:release/1 >/dev/null 2>&1 && bad "Push auf release/* ging durch" || ok
git push -q origin HEAD:feature/y >/dev/null 2>&1 && ok || bad "Push auf freien Branch blockiert"
git checkout -q .agent-rules.json 2>/dev/null || true

# ---------------------------------------------------------------- guard-git.sh
g() {  # g <erwartung block|allow> <befehl>
  local want="$1" cmd="$2" json rc
  if command -v jq >/dev/null 2>&1; then
    json="$(jq -n --arg c "$cmd" '{tool_name:"Bash", tool_input:{command:$c}}')"
  else
    json="$(python3 -I -c 'import json,sys; print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$cmd")"
  fi
  printf '%s' "$json" | bash "$guard" >/dev/null 2>&1; rc=$?
  if [ "$want" = block ]; then [ $rc -eq 2 ] && ok || bad "guard ließ durch: $cmd (rc=$rc)"
  else [ $rc -eq 0 ] && ok || bad "guard blockierte: $cmd (rc=$rc)"; fi
}
git checkout -q agent/x
# Kern §Nie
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
g allow 'git commit -m "erklärt --no-verify im Text"'
g block 'git switch --discard-changes main'
g allow 'git switch -c agent/neu'
g allow 'git commit -uno -m x'
g allow 'git config get core.hooksPath'
g block 'git config set core.hooksPath x'
g allow 'printf "%s\\n" "Text: git push --force ist verboten"'
g allow 'FOO=1 git status'
g block 'FOO=1 git push -f'
# Kern §Nur auf Anordnung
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
# erlaubt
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
# Nicht-Bash-Werkzeug
printf '{"tool_name":"Edit","tool_input":{"file_path":"x"}}' | bash "$guard" >/dev/null 2>&1 && ok || bad "guard blockierte Nicht-Bash-Werkzeug"
# Push ohne Refspec auf main
git checkout -q main
g block 'git push'
g block 'git push origin'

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
  expect() { [ "$1" = "$2" ] && ok || bad "stop-check $3: erwartet $1, erhalten $2"; }

  start s1; touch bad.flag
  expect 0 "$(stop s1)" "ohne Änderung, check rot"
  echo y >> x.txt
  expect 2 "$(stop s1)" "Änderung, check rot"
  grep -q 'exited with' "$work/stop.err" && ok || bad "stop-check nennt den Grund nicht"
  expect 0 "$(stop s1 true)" "stop_hook_active"
  rm bad.flag
  expect 0 "$(stop s1)" "Änderung, check grün"
  git checkout -q x.txt

  start s2; touch bad.flag; echo plan > PLAN.md; mkdir -p tmp && echo t > tmp/a
  expect 0 "$(stop s2)" "nur PLAN.md und tmp/ geändert"
  rm -rf PLAN.md tmp

  start s3; echo z >> x.txt && git add x.txt && git -c core.hooksPath=/dev/null commit -q -m z
  [ -z "$(git status --porcelain)" ] && ok || bad "Baum nach Commit nicht sauber"
  expect 2 "$(stop s3)" "Änderung nur als Commit"

  start s4; echo w >> x.txt; start s4 resume
  expect 2 "$(stop s4)" "resume überschreibt den Start nicht"
  git checkout -q x.txt

  expect 0 "$(stop unbekannt)" "ohne Start-Eintrag"

  start s5; echo v >> x.txt
  printf '{ "rules_version": "3.0.0", "check": "sleep 5", "check_timeout_s": 1 }\n' > .agent-rules.json
  expect 2 "$(stop s5)" "Zeitüberschreitung"
  grep -q 'timed out' "$work/stop.err" && ok || bad "Zeitüberschreitung nicht benannt"
  printf '{ "rules_version": "3.0.0", "check": "kein-solches-werkzeug-xyz" }\n' > .agent-rules.json
  expect 2 "$(stop s5)" "Werkzeug fehlt"
  grep -q 'tool missing' "$work/stop.err" && ok || bad "fehlendes Werkzeug nicht benannt"
  printf '{ "rules_version": "3.0.0" }\n' > .agent-rules.json
  expect 0 "$(stop s5)" "ohne check"

  # Stop aus einem Unterverzeichnis erkennt Änderungen im ganzen Repo
  mkdir -p sub && echo k > sub/k.txt && git add sub && git -c core.hooksPath=/dev/null commit -q -m sub
  printf '{ "rules_version": "3.0.0", "check": "test ! -f bad.flag" }\n' > .agent-rules.json; touch bad.flag
  start s6; echo q >> x.txt
  expect 2 "$(cd sub && printf '{"session_id":"s6","stop_hook_active":false}' | bash "$H/stop-check.sh" 2>/dev/null; echo $?)" "Stop aus Unterverzeichnis, Änderung außerhalb"
  git checkout -q x.txt; rm -f bad.flag
  # TaskCompleted: nur im Agent-Team (teammate_name), nur bei geändertem Baum, Zähler je Session+Aufgabe
  printf '{ "rules_version": "3.0.0", "check": "test ! -f bad.flag" }\n' > .agent-rules.json
  git checkout -q x.txt; git add .agent-rules.json && git -c core.hooksPath=/dev/null commit -q -m cfg2
  task() { local tm=',"teammate_name":"dev"'; [ "${3:-}" = solo ] && tm=''
    printf '{"hook_event_name":"TaskCompleted","session_id":"%s","task_id":"%s"%s}' "$1" "$2" "$tm" | bash "$H/stop-check.sh" 2>"$work/stop.err"; echo $?; }
  touch bad.flag
  expect 0 "$(task t 7)" "TaskCompleted ohne Änderung am Baum"
  echo u >> x.txt
  expect 0 "$(task t 7 solo)" "TaskCompleted außerhalb eines Teams"
  expect 2 "$(task t 7)" "TaskCompleted, check rot (1)"
  grep -q 'task-check' "$work/stop.err" && ok || bad "TaskCompleted-Meldung fehlt"
  expect 2 "$(task t 7)" "TaskCompleted, check rot (2)"
  expect 0 "$(task t 7)" "TaskCompleted nach zwei Blocks"
  expect 2 "$(task t2 7)" "gleiche Aufgaben-ID in neuer Session wird wieder geprüft"
  rm bad.flag
  expect 0 "$(task t3 8)" "TaskCompleted, check grün"
  [ ! -f "$(git rev-parse --absolute-git-dir)/agent-rules/session/task-t3-8" ] && ok || bad "Zähler bleibt nach Grün liegen"
  git checkout -q x.txt

  # session-start: Kern einspielen (Plugin), veraltete Fassung, SubagentStart, Größe
  inj() { printf '{"session_id":"%s","source":"%s"}' "$1" "$2" | bash "$H/session-start.sh" --inject-core; }
  out="$(inj i1 compact)"
  printf '%s' "$out" | grep -q '## End states' && ok || bad "Kern wird ohne AGENTS.md nicht eingespielt"
  n_chars="$(printf '%s' "$out" | python3 -I -c 'import sys; print(len(sys.stdin.read()))' 2>/dev/null || printf '%s' "$out" | wc -m | tr -d ' ')"
  [ "$n_chars" -lt 10000 ] && ok || bad "eingespielter Kern hat $n_chars Zeichen (Grenze 10.000)"
  [ -z "$(inj i3 resume)" ] && ok || bad "Kern wird bei resume erneut eingespielt"
  { echo '<!-- agent-rules:core:begin -->'; cat "$here/core/CORE.md"; echo '<!-- agent-rules:core:end -->'; } > AGENTS.md
  [ -z "$(inj i2 startup)" ] && ok || bad "Kern wird trotz aktueller Fassung in AGENTS.md eingespielt"
  [ -f "$(git rev-parse --absolute-git-dir)/agent-rules/session/i2" ] && ok || bad "startup schreibt keinen Start-Eintrag"
  [ -f "$(git rev-parse --absolute-git-dir)/agent-rules/session/i1" ] && ok || bad "compact/clear ohne Eintrag legt keinen Start-Eintrag an"
  printf 'X\nY\n' > "$(git rev-parse --absolute-git-dir)/agent-rules/session/i1"
  inj i1 compact >/dev/null
  [ "$(head -1 "$(git rev-parse --absolute-git-dir)/agent-rules/session/i1")" = "X" ] && ok || bad "compact überschreibt einen vorhandenen Start-Eintrag"
  printf '# Projekt\n' > CLAUDE.md
  inj i4 startup | grep -q '## End states' && ok || bad "Kern fehlt, obwohl CLAUDE.md AGENTS.md nicht einbindet"
  rm CLAUDE.md
  { echo '<!-- agent-rules:core:begin -->'; echo 'alte Fassung'; echo '<!-- agent-rules:core:end -->'; } > AGENTS.md
  inj i5 startup | grep -q '## End states' && ok || bad "veraltete Fassung in AGENTS.md unterdrückt den Kern"
  sub="$(printf '{"session_id":"s","agent_type":"Explore"}' | bash "$H/session-start.sh" --inject-subagent)"
  printf '%s' "$sub" | jq -e '.hookSpecificOutput.hookEventName == "SubagentStart" and (.hookSpecificOutput.additionalContext | test("## Never") and test("## Sub-agents"))' >/dev/null && ok || bad "SubagentStart liefert keinen gültigen Kontext"
  printf '%s' "$sub" | jq -e '.hookSpecificOutput.additionalContext | test("older")' >/dev/null && ok || bad "Sub-Agenten-Auszug ohne Vorrangsatz"
  # Plugin-Stop-Hook tritt zurück, wenn dieselben Hooks per install.sh installiert UND registriert sind
  printf '{"session_id":"p","source":"startup"}' | bash "$H/session-start.sh"; echo w >> x.txt; touch bad.flag
  mkdir -p .claude/hooks && touch .claude/hooks/agent-rules-stop-check.sh
  pstop() { printf '{"session_id":"p"}' | CLAUDE_PLUGIN_ROOT="$here" CLAUDE_PROJECT_DIR="$PWD" bash "$H/stop-check.sh" 2>/dev/null; echo $?; }
  expect 2 "$(pstop)" "Plugin-Hook tritt zurück, obwohl der installierte Hook nicht registriert ist"
  printf '{"hooks":{"Stop":[{"hooks":[{"command":"x/agent-rules-stop-check.sh"}]}]}}' > .claude/settings.json
  expect 0 "$(pstop)" "Plugin-Hook läuft trotz installierter, registrierter Hooks"
  out="$(printf '{"session_id":"p2","source":"startup"}' | CLAUDE_PLUGIN_ROOT="$here" CLAUDE_PROJECT_DIR="$PWD" bash "$H/session-start.sh" --inject-core)"
  printf '%s' "$out" | grep -q 'older core block' && ok || bad "Plugin spielt den Kern bei veralteter AGENTS.md nicht ein (Kopfzeile fehlt)"
  rm -rf .claude bad.flag; git checkout -q x.txt
  rm -f AGENTS.md
  cd "$work/repo"
fi

# ---------------------------------------------------------------- Budget und Plugin-Paket
# Agentensichtbare Texte sind englisch (keine deutschen Kernverweise in Meldungen)
if grep -rn 'Kern §\|Nur auf Anordnung\|Endzustände' "$here/hooks" "$here/git-hooks" "$here/install.sh" "$here/core" "$here/skills" "$here/agents" | grep -v ':[[:space:]]*#' >/dev/null; then
  bad "deutsche Kernverweise in agentensichtbaren Texten"
else ok; fi
mkdir -p "$work/repo/.claude/skills/klaeren" && printf -- '---\nname: klaeren\n---\n' > "$work/repo/.claude/skills/klaeren/SKILL.md"
bash "$here/install.sh" "$work/repo" >/dev/null 2>&1
[ ! -d "$work/repo/.claude/skills/klaeren" ] && [ -f "$work/repo/.claude/skills/clarify/SKILL.md" ] && ok || bad "altes Skill-Verzeichnis klaeren bleibt nach dem Update liegen"
core_lines="$(wc -l < "$here/core/CORE.md" | tr -d ' ')"
[ "$core_lines" -le 150 ] && ok || bad "Kern hat $core_lines Zeilen (Budget 150, DESIGN §2)"
for d in "$here"/skills/*/; do
  n="$(basename "$d")"; f="$d/SKILL.md"
  [ "$(sed -n 's/^name: //p' "$f" | head -1)" = "$n" ] && ok || bad "Skill $n: name passt nicht zum Ordner"
  dl="$(sed -n 's/^description: //p' "$f" | head -1 | wc -c | tr -d ' ')"
  [ "$dl" -gt 40 ] && [ "$dl" -le 1536 ] && ok || bad "Skill $n: description fehlt oder ist zu lang ($dl Zeichen)"
  [ "$(wc -l < "$f" | tr -d ' ')" -le 300 ] && ok || bad "Skill $n: mehr als 300 Zeilen"
done
if command -v jq >/dev/null 2>&1; then
  jq -e '.name == "agent-rules"' "$here/.claude-plugin/plugin.json" >/dev/null && ok || bad "plugin.json ohne name"
  src_dir="$(jq -r '.plugins[0].source' "$here/../.claude-plugin/marketplace.json")"
  [ -f "$here/../$src_dir/.claude-plugin/plugin.json" ] && ok || bad "Marketplace-Quelle $src_dir enthält kein Plugin"
  for c in $(jq -r '.hooks[][].hooks[].command' "$here/hooks/hooks.json" | sed -e 's/^"\${CLAUDE_PLUGIN_ROOT}\///' -e 's/".*//'); do
    [ -x "$here/$c" ] && ok || bad "hooks.json verweist auf fehlendes Skript $c"
  done
  [ "$(jq -r '.hooks.PreToolUse[0].matcher' "$here/hooks/hooks.json")" = "Bash" ] && ok || bad "Plugin-PreToolUse ohne Matcher Bash"
  jq -e '[.hooks.TaskCompleted[].hooks[] | select(.command|test("stop-check"))] | length == 1' .claude/settings.json >/dev/null && ok || bad "install.sh registriert TaskCompleted nicht"
fi
git init -q -b main "$work/gitonly" && bash "$here/install.sh" "$work/gitonly" --git-only >/dev/null 2>&1
[ -x "$work/gitonly/.githooks/pre-push" ] && [ ! -d "$work/gitonly/.claude" ] && [ -f "$work/gitonly/.agent-rules.json" ] && ok || bad "--git-only richtet mehr oder weniger als git-Hooks und Konfiguration ein"

# ---------------------------------------------------------------- Bekannte Lücken (dokumentiert)
echo "Bekannte Lücken (werden bewusst nicht erkannt, DESIGN §5.1):"
for c in 'git config alias.p "push -f" && git p' 'sh -c "git push -f"' 'eval "git push -f"' './tools/force-push.sh'; do
  json="$(jq -n --arg c "$c" '{tool_name:"Bash", tool_input:{command:$c}}' 2>/dev/null)"
  printf '%s' "$json" | bash "$guard" >/dev/null 2>&1 && echo "  durch: $c" || echo "  blockiert: $c"
done
echo "  (Die git-Hooks fangen Force-Push und Push auf geschützte Branches trotzdem ab, außer bei --no-verify.)"

echo
echo "Ergebnis: $pass bestanden, $failn fehlgeschlagen"
[ $failn -eq 0 ]

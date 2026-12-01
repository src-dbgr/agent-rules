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
git add .gitignore .agent-rules.json .claude .githooks >/dev/null 2>&1

git init -q -b main "$work/husky" && git -C "$work/husky" config core.hooksPath .husky
bash "$here/install.sh" "$work/husky" >/dev/null 2>&1 && bad "install überschreibt fremdes core.hooksPath" || ok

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

# ---------------------------------------------------------------- Bekannte Lücken (dokumentiert)
echo "Bekannte Lücken (werden bewusst nicht erkannt, DESIGN §5.1):"
for c in 'git config alias.p "push -f" && git p' 'sh -c "git push -f"' 'eval "git push -f"' './scripts/force-push.sh'; do
  json="$(jq -n --arg c "$c" '{tool_name:"Bash", tool_input:{command:$c}}' 2>/dev/null)"
  printf '%s' "$json" | bash "$guard" >/dev/null 2>&1 && echo "  durch: $c" || echo "  blockiert: $c"
done
echo "  (Die git-Hooks fangen Force-Push und Push auf geschützte Branches trotzdem ab, außer bei --no-verify.)"

echo
echo "Ergebnis: $pass bestanden, $failn fehlgeschlagen"
[ $failn -eq 0 ]

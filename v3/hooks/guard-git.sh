#!/usr/bin/env bash
# agent-rules v3 — guard-git.sh: Claude-Code-PreToolUse-Hook für Bash (DESIGN §5.3)
#
# Blockiert vor der Ausführung (Exit 2, Grund auf stderr):
#   Kern §Nie:               --no-verify / commit -n, core.hooksPath umbiegen
#   Kern §Nur auf Anordnung: Force-Push, Push auf geschützte Branches, Remote-Branch löschen,
#                            branch -D, reset --hard, checkout -f / checkout -- ., restore .,
#                            clean -f, stash drop/clear
#
# Best effort: Musterprüfung auf dem Befehlstext. Aliase, Skripte, eval und Ähnliches werden
# nicht erkannt (DESIGN §5.1). Verlässlicher sind die git-Hooks in .githooks/.
# Kompatibel mit bash 3.2 (macOS).

set -u
set -f   # keine Dateinamen-Expansion beim Zerlegen des Befehls

block() {
  printf 'agent-rules guard-git: %s\n' "$1" >&2
  printf 'Siehe Kern §Hooks und Berechtigungen: Ist die Aktion angeordnet, nenne dem Nutzer den Befehl; er führt ihn selbst aus.\n' >&2
  exit 2
}
trap 'printf "agent-rules guard-git: interner Fehler in Zeile %s — vorsichtshalber blockiert\n" "$LINENO" >&2; exit 2' ERR

input="$(cat)"

# Plugin-Hook tritt zurück, wenn dieselbe Prüfung per install.sh im Projekt liegt (keine Doppelläufe).
if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ]; then
  case "$(cd "$(dirname "$0")" && pwd)" in
    "$CLAUDE_PLUGIN_ROOT"*)
      [ -f "${CLAUDE_PROJECT_DIR:-.}/.claude/hooks/agent-rules-guard-git.sh" ] &&
        grep -q 'agent-rules-guard-git.sh' "${CLAUDE_PROJECT_DIR:-.}/.claude/settings.json" 2>/dev/null && exit 0 ;;
  esac
fi

# --- Befehl aus dem Hook-JSON lesen --------------------------------------------------------
extract() {
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$input" | jq -r 'if .tool_name == "Bash" then (.tool_input.command // "") else "" end'
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s' "$input" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
print(d.get("tool_input",{}).get("command","") if d.get("tool_name")=="Bash" else "")'
  else
    # Letzter Ausweg: der rohe Text wird geprüft (mehr Fehlalarme, nie weniger Schutz).
    printf '%s' "$input"
  fi
}
cmd="$(extract)"
[ -z "$cmd" ] && exit 0

# --- geschützte Branches ------------------------------------------------------------------
root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
PROTECTED=()
if [ -n "$root" ] && [ -f "$root/.agent-rules.json" ] && command -v jq >/dev/null 2>&1; then
  while IFS= read -r b; do [ -n "$b" ] && PROTECTED+=("$b"); done \
    < <(jq -r '(.protected_branches // ["main","master"])[]' "$root/.agent-rules.json")
fi
[ "${#PROTECTED[@]}" -eq 0 ] && PROTECTED=(main master)

is_protected() {
  local pat
  for pat in "${PROTECTED[@]}"; do
    # shellcheck disable=SC2053
    [[ "$1" == $pat ]] && return 0
  done
  return 1
}

current_branch() { git rev-parse --abbrev-ref HEAD 2>/dev/null || echo ""; }

# --- je Teilbefehl prüfen ------------------------------------------------------------------
NL=$'\n'
segments="$cmd"
segments="${segments//&&/$NL}"; segments="${segments//||/$NL}"
segments="${segments//;/$NL}";  segments="${segments//|/$NL}"

check_segment() {
  local seg="$1"
  # Tokens (einfache Aufteilung an Leerraum, Anführungszeichen werden entfernt)
  local -a t=()
  local w
  # Anführungszeichen beachten (xargs); bei unpaarigen Zeichen einfache Aufteilung an Leerraum
  local toks
  if toks="$(printf '%s' "$seg" | xargs -n1 printf '%s\n' 2>/dev/null)"; then
    while IFS= read -r w; do t+=("$w"); done <<< "$toks"
  else
    for w in $seg; do t+=("$(printf '%s' "$w" | tr -d "\"'")"); done
  fi
  local n=${#t[@]} i=0
  # git muss an Befehlsposition stehen (davor nur VAR=wert, sudo, command, exec, env, time, nice);
  # so werden Textzeilen (z. B. aus Heredocs oder Commit-Nachrichten) nicht als Befehle gelesen
  while [ $i -lt $n ]; do
    case "${t[$i]}" in
      *=*|sudo|command|exec|env|time|nice) i=$((i+1)) ;;
      *) break ;;
    esac
  done
  [ $i -lt $n ] && [ "${t[$i]##*/}" = "git" ] || return 0
  i=$((i+1))
  # globale Optionen überspringen
  while [ $i -lt $n ]; do
    case "${t[$i]}" in
      -c) case "${t[$((i+1))]:-}" in
            [cC][oO][rR][eE].[hH][oO][oO][kK][sS][pP][aA][tT][hH]*) block "git -c core.hooksPath=… schaltet Hooks ab (Kern §Nie)." ;;
          esac
          i=$((i+2)) ;;
      -C|--git-dir|--work-tree|--namespace) i=$((i+2)) ;;
      -*) i=$((i+1)) ;;
      *) break ;;
    esac
  done
  [ $i -ge $n ] && return 0
  local sub="${t[$i]}"; i=$((i+1))
  local -a a=()
  while [ $i -lt $n ]; do a+=("${t[$i]}"); i=$((i+1)); done
  local x

  case "$sub" in
    merge|am|rebase|cherry-pick|revert|push)
      for x in ${a[@]+"${a[@]}"}; do
        [ "$x" = "--no-verify" ] && block "git $sub --no-verify umgeht Hooks (Kern §Nie)."
      done ;;
  esac

  case "$sub" in
    config)
      local hp=0 ro=0 wr=0 nonopt=0
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          [cC][oO][rR][eE].[hH][oO][oO][kK][sS][pP][aA][tT][hH]*) hp=1; nonopt=$((nonopt+1)) ;;
          --get|--get-all|--get-regexp|--list|-l|get|list) ro=1 ;;
          --unset|--unset-all|--add|--replace-all|--edit|-e|set|unset|edit) wr=1 ;;
          --*|-*) ;;
          *) nonopt=$((nonopt+1)) ;;
        esac
      done
      # Lesend: --get… oder nur der Schlüssel ohne Wert und ohne schreibende Option
      if [ $hp -eq 1 ] && { [ $wr -eq 1 ] || { [ $ro -eq 0 ] && [ $nonopt -ge 2 ]; }; }; then
        block "core.hooksPath zu ändern ist nicht erlaubt (Kern §Nie)."
      fi ;;

    commit)
      local skip=0
      for x in ${a[@]+"${a[@]}"}; do
        if [ $skip -eq 1 ]; then skip=0; continue; fi
        case "$x" in
          --no-verify) block "git commit --no-verify umgeht Hooks (Kern §Nie)." ;;
          -m|-F|-C|-c|--message|--file|--reuse-message|--reedit-message|--author|--date|--fixup|--squash|--trailer|--template|-t) skip=1 ;;
          --*) ;;
          -*)
            case "$x" in -u*) ;; -*n*) block "git commit -n umgeht Hooks (Kern §Nie)." ;; esac
            case "$x" in *[mFCct]) skip=1 ;; esac ;;
        esac
      done ;;

    switch)
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          --discard-changes|-f|--force) block "git switch --discard-changes verwirft Änderungen; nur auf Anordnung." ;;
        esac
      done ;;

    push)
      local -a refs=()
      local x2 remote_seen=0 all=0
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          -f|--force|--force-with-lease*|--force-if-includes|--mirror) block "Force-Push ist nur auf Anordnung erlaubt (Kern §Nur auf Anordnung)." ;;
          -d|--delete|--prune) block "Löschen von Remote-Branches ist nur auf Anordnung erlaubt." ;;
          --all|--branches) all=1 ;;
          -*) case "$x" in -*f*) [ "${x:0:2}" != "--" ] && block "Force-Push ist nur auf Anordnung erlaubt." ;; esac ;;
          *) if [ $remote_seen -eq 0 ]; then remote_seen=1; else refs+=("$x"); fi ;;
        esac
      done
      [ $all -eq 1 ] && block "git push --all schließt geschützte Branches ein."
      if [ ${#refs[@]} -eq 0 ]; then
        x2="$(current_branch)"
        [ -n "$x2" ] && is_protected "$x2" && block "Push auf geschützten Branch \"$x2\" ist nur auf Anordnung erlaubt."
      fi
      for x in ${refs[@]+"${refs[@]}"}; do
        case "$x" in
          +*) block "Push mit +refspec ist ein Force-Push." ;;
          :*) block "Push mit :refspec löscht einen Remote-Branch." ;;
        esac
        x2="${x##*:}"; x2="${x2#refs/heads/}"
        [ "$x2" = "HEAD" ] && x2="$(current_branch)"
        is_protected "$x2" && block "Push auf geschützten Branch \"$x2\" ist nur auf Anordnung erlaubt."
      done ;;

    branch)
      local del=0 force=0
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          -D) block "git branch -D ist nur auf Anordnung erlaubt." ;;
          --delete) del=1 ;;
          --force) force=1 ;;
          --*) ;;
          -*) case "$x" in *d*) del=1 ;; esac; case "$x" in *f*) force=1 ;; esac ;;
        esac
      done
      [ $del -eq 1 ] && [ $force -eq 1 ] && block "Erzwungenes Löschen eines Branches ist nur auf Anordnung erlaubt." ;;

    reset)
      for x in ${a[@]+"${a[@]}"}; do
        [ "$x" = "--hard" ] && block "git reset --hard ist nur auf Anordnung erlaubt."
      done ;;

    checkout)
      local dd=0
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          -f|--force) block "git checkout -f verwirft Änderungen; nur auf Anordnung." ;;
          --) dd=1 ;;
          .|:/|'*'|./) [ $dd -eq 1 ] || [ ${#a[@]} -eq 1 ] && block "Pauschales git checkout verwirft Änderungen; nur auf Anordnung." ;;
        esac
      done ;;

    restore)
      local staged=0 worktree=0 broad=0
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          -S|--staged) staged=1 ;;
          -W|--worktree) worktree=1 ;;
          .|:/|'*'|./) broad=1 ;;
        esac
      done
      if [ $broad -eq 1 ] && { [ $staged -eq 0 ] || [ $worktree -eq 1 ]; }; then
        block "Pauschales git restore verwirft Änderungen; nur auf Anordnung."
      fi ;;

    clean)
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          --force) block "git clean -f ist nur auf Anordnung erlaubt." ;;
          --*) ;;
          -*f*) block "git clean -f ist nur auf Anordnung erlaubt." ;;
        esac
      done ;;

    stash)
      case "${a[0]:-}" in
        drop|clear) block "git stash ${a[0]} ist nur auf Anordnung erlaubt." ;;
      esac ;;
  esac
  return 0
}

while IFS= read -r seg; do
  [ -n "$seg" ] && check_segment "$seg"
done <<EOF
$segments
EOF

exit 0

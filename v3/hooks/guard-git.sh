#!/usr/bin/env bash
# agent-rules v3 — guard-git.sh: Claude-Code-PreToolUse-Hook für Bash (DESIGN §5.3)
#
# Blockiert vor der Ausführung (Exit 2, Grund auf stderr):
#   core "Never":               --no-verify / commit -n, core.hooksPath umbiegen
#   core "Only when ordered": Force-Push, Push auf geschützte Branches, Remote-Branch löschen,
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
  printf 'See core, "Hooks and permissions": if the action was ordered, give the user the command; they run it themselves.\n' >&2
  exit 2
}
trap 'printf "agent-rules guard-git: internal error at line %s — blocked to be safe\n" "$LINENO" >&2; exit 2' ERR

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
            [cC][oO][rR][eE].[hH][oO][oO][kK][sS][pP][aA][tT][hH]*) block "git -c core.hooksPath=… disables hooks (core, \"Never\")." ;;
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
        [ "$x" = "--no-verify" ] && block "git $sub --no-verify bypasses hooks (core, \"Never\")."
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
        block "Changing core.hooksPath is not allowed (core, \"Never\")."
      fi ;;

    commit)
      local skip=0
      for x in ${a[@]+"${a[@]}"}; do
        if [ $skip -eq 1 ]; then skip=0; continue; fi
        case "$x" in
          --no-verify) block "git commit --no-verify bypasses hooks (core, \"Never\")." ;;
          -m|-F|-C|-c|--message|--file|--reuse-message|--reedit-message|--author|--date|--fixup|--squash|--trailer|--template|-t) skip=1 ;;
          --*) ;;
          -*)
            case "$x" in -u*) ;; -*n*) block "git commit -n bypasses hooks (core, \"Never\")." ;; esac
            case "$x" in *[mFCct]) skip=1 ;; esac ;;
        esac
      done ;;

    switch)
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          --discard-changes|-f|--force) block "git switch --discard-changes discards changes; only when ordered." ;;
        esac
      done ;;

    push)
      local -a refs=()
      local x2 remote_seen=0 all=0
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          -f|--force|--force-with-lease*|--force-if-includes|--mirror) block "Force push only when ordered (core, \"Only when ordered\")." ;;
          -d|--delete|--prune) block "Deleting remote branches only when ordered." ;;
          --all|--branches) all=1 ;;
          -*) case "$x" in -*f*) [ "${x:0:2}" != "--" ] && block "Force push only when ordered." ;; esac ;;
          *) if [ $remote_seen -eq 0 ]; then remote_seen=1; else refs+=("$x"); fi ;;
        esac
      done
      [ $all -eq 1 ] && block "git push --all includes protected branches."
      if [ ${#refs[@]} -eq 0 ]; then
        x2="$(current_branch)"
        [ -n "$x2" ] && is_protected "$x2" && block "Push to protected branch \"$x2\" only when ordered."
      fi
      for x in ${refs[@]+"${refs[@]}"}; do
        case "$x" in
          +*) block "Push with +refspec is a force push." ;;
          :*) block "Push with :refspec deletes a remote branch." ;;
        esac
        x2="${x##*:}"; x2="${x2#refs/heads/}"
        [ "$x2" = "HEAD" ] && x2="$(current_branch)"
        is_protected "$x2" && block "Push to protected branch \"$x2\" only when ordered."
      done ;;

    branch)
      local del=0 force=0
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          -D) block "git branch -D only when ordered." ;;
          --delete) del=1 ;;
          --force) force=1 ;;
          --*) ;;
          -*) case "$x" in *d*) del=1 ;; esac; case "$x" in *f*) force=1 ;; esac ;;
        esac
      done
      [ $del -eq 1 ] && [ $force -eq 1 ] && block "Force-deleting a branch only when ordered." ;;

    reset)
      for x in ${a[@]+"${a[@]}"}; do
        [ "$x" = "--hard" ] && block "git reset --hard only when ordered."
      done ;;

    checkout)
      local dd=0
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          -f|--force) block "git checkout -f discards changes; only when ordered." ;;
          --) dd=1 ;;
          .|:/|'*'|./) [ $dd -eq 1 ] || [ ${#a[@]} -eq 1 ] && block "Wholesale git checkout discards changes; only when ordered." ;;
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
        block "Wholesale git restore discards changes; only when ordered."
      fi ;;

    clean)
      for x in ${a[@]+"${a[@]}"}; do
        case "$x" in
          --force) block "git clean -f only when ordered." ;;
          --*) ;;
          -*f*) block "git clean -f only when ordered." ;;
        esac
      done ;;

    stash)
      case "${a[0]:-}" in
        drop|clear) block "git stash ${a[0]} only when ordered." ;;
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

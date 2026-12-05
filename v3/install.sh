#!/usr/bin/env bash
# agent-rules v3 — install.sh (DESIGN §8)
#
#   bash v3/install.sh <projektverzeichnis> [--force] [--hooks-only | --git-only] [--check "<befehl>"]
#
# Richtet im Zielprojekt ein:
#   Kern            zwischen Markierungen in AGENTS.md; @AGENTS.md in CLAUDE.md, falls nötig
#   git-Hooks       .githooks/pre-push, .githooks/pre-commit  + core.hooksPath = .githooks
#   Claude Code     .claude/hooks/ (guard-git, session-start, stop-check), Einträge in
#                   .claude/settings.json; .claude/agents/reviewer.md; .claude/skills/*
#   Konfiguration   .agent-rules.json (nur falls nicht vorhanden), tmp/ in .gitignore
#
# --hooks-only richtet nur die git- und Claude-Code-Hooks ein (z. B. für v2-Projekte).
# --git-only richtet nur die git-Hooks ein — passend zum Plugin (/plugin install agent-rules@agent-rules),
#   das Kern, Skills, reviewer und Claude-Code-Hooks selbst mitbringt.
# Überschreibt nichts Fremdes ohne --force: ein anderes core.hooksPath, abweichende Hook-,
# Agent- oder Skill-Dateien führen zum Abbruch. Meldet am Ende, was nicht eingerichtet wurde.

set -euo pipefail

src="$(cd "$(dirname "$0")" && pwd)"
target=""; force=0; hooks_only=0; git_only=0; check_cmd=""
while [ $# -gt 0 ]; do
  case "$1" in
    --force) force=1 ;;
    --hooks-only) hooks_only=1 ;;
    --git-only) git_only=1; hooks_only=1 ;;
    --check) shift; check_cmd="${1:-}" ;;
    -*) echo "install: unbekannte Option $1" >&2; exit 64 ;;
    *) target="$1" ;;
  esac
  shift
done
[ -n "$target" ] || { echo "Aufruf: bash v3/install.sh <projektverzeichnis> [--force] [--hooks-only] [--check \"<befehl>\"]" >&2; exit 64; }
target="$(cd "$target" && pwd)"
git -C "$target" rev-parse --show-toplevel >/dev/null 2>&1 \
  || { echo "install: $target ist kein git-Repository" >&2; exit 1; }
target="$(git -C "$target" rev-parse --show-toplevel)"

missing=(); warnings=()
note() { missing+=("$1"); }
warn() { warnings+=("$1"); }
die()  { echo "install: $*" >&2; exit 1; }

# Kopiert, ohne Fremdes still zu überschreiben
place() {  # place <quelle> <ziel> [modus]
  local s="$1" d="$2" m="${3:-}"
  if [ -f "$d" ] && ! cmp -s "$s" "$d" && [ $force -eq 0 ]; then
    die "$d existiert mit anderem Inhalt; mit --force überschreiben."
  fi
  mkdir -p "$(dirname "$d")"; cp "$s" "$d"
  [ -n "$m" ] && chmod "$m" "$d"
  return 0
}

# --- git-Hooks ---------------------------------------------------------------------------
current="$(git -C "$target" config --local --get core.hooksPath || true)"
if [ -n "$current" ] && [ "$current" != ".githooks" ] && [ $force -eq 0 ]; then
  die "core.hooksPath ist bereits \"$current\" (z. B. husky). Nicht überschrieben; mit --force erzwingen oder Hooks dort verketten."
fi
gitdir="$(git -C "$target" rev-parse --git-common-dir)"
case "$gitdir" in /*) ;; *) gitdir="$target/$gitdir" ;; esac
for h in pre-push pre-commit; do
  if [ -z "$current" ] && [ -x "$gitdir/hooks/$h" ] && [ $force -eq 0 ]; then
    die "$gitdir/hooks/$h existiert und würde durch core.hooksPath stillgelegt. Mit --force erzwingen oder vorher verketten."
  fi
done
for h in pre-push pre-commit; do place "$src/git-hooks/$h" "$target/.githooks/$h" +x; done
git -C "$target" config --local core.hooksPath .githooks

# --- Konfiguration -----------------------------------------------------------------------
cfg="$target/.agent-rules.json"
if [ ! -f "$cfg" ]; then
  if command -v jq >/dev/null 2>&1; then
    jq -n --arg c "$check_cmd" \
      '{rules_version:"3.0.0", check_timeout_s:300, protected_branches:["main","master"]}
       + (if $c == "" then {} else {check:$c} end)' > "$cfg"
  else
    printf '{\n  "rules_version": "3.0.0",\n  "check_timeout_s": 300,\n  "protected_branches": ["main", "master"]\n}\n' > "$cfg"
    [ -n "$check_cmd" ] && note "jq fehlt: --check nicht in .agent-rules.json eingetragen"
  fi
fi

# --- Claude-Code-Hooks -------------------------------------------------------------------
if [ $git_only -eq 0 ]; then
place "$src/hooks/guard-git.sh"      "$target/.claude/hooks/agent-rules-guard-git.sh" +x
place "$src/hooks/agent-rules-lib.sh" "$target/.claude/hooks/agent-rules-lib.sh"
place "$src/hooks/session-start.sh"  "$target/.claude/hooks/agent-rules-session-start.sh" +x
place "$src/hooks/stop-check.sh"     "$target/.claude/hooks/agent-rules-stop-check.sh" +x

settings="$target/.claude/settings.json"
hp='"$CLAUDE_PROJECT_DIR"/.claude/hooks'
if command -v jq >/dev/null 2>&1; then
  [ -f "$settings" ] || echo '{}' > "$settings"
  stop_timeout="$(( $(jq -r '.check_timeout_s // 300' "$cfg") + 60 ))"
  tmpf="$(mktemp)"
  jq --arg guard "$hp/agent-rules-guard-git.sh" \
     --arg start "$hp/agent-rules-session-start.sh" \
     --arg stop  "$hp/agent-rules-stop-check.sh" \
     --argjson to "$stop_timeout" '
    def has_cmd($ev; $c): any(.hooks[$ev][]?; any(.hooks[]?; .command == $c));
    .hooks //= {} |
    (if has_cmd("PreToolUse"; $guard) then . else
      .hooks.PreToolUse += [{"matcher":"Bash","hooks":[{"type":"command","command":$guard}]}] end) |
    (if has_cmd("SessionStart"; $start) then . else
      .hooks.SessionStart += [{"matcher":"startup","hooks":[{"type":"command","command":$start}]}] end) |
    (if has_cmd("Stop"; $stop) then . else
      .hooks.Stop += [{"hooks":[{"type":"command","command":$stop,"timeout":$to}]}] end) |
    (if has_cmd("TaskCompleted"; $stop) then . else
      .hooks.TaskCompleted += [{"hooks":[{"type":"command","command":$stop,"timeout":$to}]}] end)
  ' "$settings" > "$tmpf"
  mv "$tmpf" "$settings"
else
  note "jq fehlt: Hook-Einträge nicht in .claude/settings.json geschrieben (siehe DESIGN §8)"
fi
fi  # git_only

# --- Kern, Agent, Skills -------------------------------------------------------------------
if [ $hooks_only -eq 0 ]; then
  place "$src/agents/reviewer.md" "$target/.claude/agents/reviewer.md"
  for d in "$src"/skills/*/; do
    n="$(basename "$d")"
    place "$d/SKILL.md" "$target/.claude/skills/$n/SKILL.md"
  done

  agents="$target/AGENTS.md"
  begin='<!-- agent-rules:core:begin (v3, nicht von Hand ändern; bash v3/install.sh aktualisiert) -->'
  end='<!-- agent-rules:core:end -->'
  block="$(printf '%s\n%s\n%s\n' "$begin" "$(cat "$src/core/CORE.md")" "$end")"
  if [ -f "$agents" ] && grep -q 'agent-rules:core:begin' "$agents"; then
    tmpf="$(mktemp)"
    BLK="$block" awk '
      BEGIN { blk = ENVIRON["BLK"] }
      /agent-rules:core:begin/ { print blk; skip=1; next }
      /agent-rules:core:end/   { skip=0; next }
      !skip { print }' "$agents" > "$tmpf"
    mv "$tmpf" "$agents"
  elif [ -f "$agents" ]; then
    printf '\n%s\n' "$block" >> "$agents"
  else
    printf '# Projektwissen\n\n<Eigenheiten des Projekts, die man im Code nicht sieht.>\n\n%s\n' "$block" > "$agents"
  fi
  if grep -q '\.agent-rules/AGENTS\.md\|Gesetzbuch v2\|LAW-' "$agents"; then
    warn "AGENTS.md enthält noch v2-Anweisungen (.agent-rules/AGENTS.md, LAW-…). Bitte entfernen, sonst widersprechen sich die Regeln."
  fi

  claude="$target/CLAUDE.md"
  if [ -f "$claude" ]; then
    grep -qxF '@AGENTS.md' "$claude" || { tmpf="$(mktemp)"; { echo '@AGENTS.md'; echo; cat "$claude"; } > "$tmpf"; mv "$tmpf" "$claude"; }
  elif [ -f "$target/CLAUDE.local.md" ]; then
    printf '@AGENTS.md\n' > "$claude"
  fi
fi

# --- tmp/ ----------------------------------------------------------------------------------
gi="$target/.gitignore"
grep -qxF 'tmp/' "$gi" 2>/dev/null || printf '\n# agent-rules v3\ntmp/\n' >> "$gi"

# --- Werkzeuge -----------------------------------------------------------------------------
command -v gitleaks >/dev/null 2>&1 || note "gitleaks fehlt: pre-commit blockiert jeden Commit, bis es installiert ist"
command -v jq >/dev/null 2>&1       || note "jq fehlt: guard-git.sh prüft dann den rohen Hook-Text; stop-check.sh und session-start.sh sind inaktiv"
command -v perl >/dev/null 2>&1     || note "perl fehlt: stop-check.sh kann check nicht mit Timeout ausführen"
[ -n "$(jq -r '.check // empty' "$cfg" 2>/dev/null)" ] || note "kein check in .agent-rules.json: Endzustand bleibt \"nicht geprüft\" (Kern §Endzustände)"

# --- Bericht -------------------------------------------------------------------------------
echo "agent-rules v3 installiert in $target$([ $git_only -eq 1 ] && echo ' (nur git-Hooks)' || { [ $hooks_only -eq 1 ] && echo ' (nur Hooks)'; })"
echo "Keine Serverschicht (DESIGN §12.3): alles hier ist lokal umgehbar."
for w in ${warnings[@]+"${warnings[@]}"}; do echo "Warnung: $w"; done
if [ ${#missing[@]} -gt 0 ]; then
  echo "Nicht eingerichtet:"
  for m in "${missing[@]}"; do echo "  - $m"; done
  exit 3
fi

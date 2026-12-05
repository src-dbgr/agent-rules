#!/usr/bin/env bash
# agent-rules v3 — SessionStart- und SubagentStart-Hook (DESIGN §5.2, §8)
#
#   session-start.sh                    Quelle "startup": HEAD und Inhalts-Hash merken (für stop-check).
#   session-start.sh --inject-core      Plugin: zusätzlich den Kern als Kontext ausgeben (startup,
#                                       clear, compact), wenn die Projekt-AGENTS.md ihn nicht in
#                                       aktueller Fassung enthält oder Claude Code sie nicht lädt.
#   session-start.sh --inject-subagent  Plugin, SubagentStart: „Nie“, „Nur auf Anordnung“ und
#                                       „Sub-Agenten“ als additionalContext an den Sub-Agenten.
# Fehler hier halten nie etwas auf: Exit 0 in jedem Fall.

set -u
here="$(cd "$(dirname "$0")" && pwd)"
mode="${1:-}"
# shellcheck source=agent-rules-lib.sh
. "$here/agent-rules-lib.sh" || exit 0

input="$(cat)"
core="$here/../core/CORE.md"
root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"

# Feld ohne jq lesen (nur für einfache String-Felder)
field() { printf '%s' "$input" | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -1; }

# Enthält die Projekt-AGENTS.md den Kern in genau dieser Fassung, und lädt Claude Code sie?
core_current_in_project() {
  local a="$root/AGENTS.md" block
  [ -f "$a" ] && [ -f "$core" ] || return 1
  block="$(awk '/agent-rules:core:begin/{f=1;next} /agent-rules:core:end/{f=0} f' "$a")"
  [ "$block" = "$(cat "$core")" ] || return 1
  if [ -f "$root/CLAUDE.md" ] || [ -f "$root/CLAUDE.local.md" ]; then
    grep -qxF '@AGENTS.md' "$root/CLAUDE.md" 2>/dev/null || return 1
  fi
  return 0
}

case "$mode" in
  --inject-subagent)
    command -v jq >/dev/null 2>&1 || exit 0
    [ -f "$core" ] || exit 0
    ctx="$(awk '/^## Nie$/{f=1} /^## Projektwissen$/{f=0} f' "$core")"
    jq -n --arg c "Regeln dieses Projekts (agent-rules v3, Auszug für Sub-Agenten; gilt vor einem älteren
Kern-Block in AGENTS.md). Schritt 5 heißt hier:
nach jeder Änderung deinen Prüfbefehl ausführen und bei Rot beheben, höchstens drei Anläufe.
Schritt 8 heißt: Abschlussbericht — den übernimmt der Hauptagent.

$ctx" '{hookSpecificOutput:{hookEventName:"SubagentStart", additionalContext:$c}}'
    exit 0 ;;
  --inject-core)
    src="$(field source)"; src="${src:-startup}"
    case "$src" in
      startup|clear|compact)
        if [ -f "$core" ] && ! core_current_in_project; then
          printf 'agent-rules v3 — Kern (gilt vor einem älteren Kern-Block in AGENTS.md):\n\n'
          cat "$core"
        fi ;;
    esac ;;
esac

# Start-Eintrag für stop-check.sh: bei startup immer neu; bei anderen Quellen (z. B. clear mit
# neuer session_id) nur, wenn für diese Session noch keiner existiert.
sid="$(field session_id | tr -cd 'A-Za-z0-9_.-')"
[ -n "$sid" ] || exit 0
git rev-parse --verify -q HEAD >/dev/null 2>&1 || exit 0
dir="$(ar_state_dir)" || exit 0
mkdir -p "$dir" || exit 0
src_now="$(field source)"
if [ -n "$src_now" ] && [ "$src_now" != "startup" ] && [ -f "$dir/$sid" ]; then exit 0; fi
head="$(git rev-parse HEAD)"
hash="$(ar_content_hash "$head")" || exit 0
printf '%s\n%s\n' "$head" "$hash" > "$dir/$sid" 2>/dev/null || true
exit 0

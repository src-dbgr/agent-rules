#!/usr/bin/env bash
# agent-rules v3 — SessionStart-Hook (DESIGN §5.2)
#
# 1. Quelle "startup": merkt HEAD und Inhalts-Hash, damit stop-check.sh erkennt, ob in dieser
#    Session etwas geändert wurde. Führt keinen check aus.
# 2. Mit --inject-core (Plugin-Betrieb): gibt den Kern als Kontext aus, wenn die Projekt-
#    AGENTS.md ihn nicht schon enthält — bei jeder Quelle, also auch nach compact/clear.
# Fehler hier halten nie etwas auf: Exit 0 in jedem Fall.

set -u
here="$(cd "$(dirname "$0")" && pwd)"
inject=0; [ "${1:-}" = "--inject-core" ] && inject=1
# shellcheck source=agent-rules-lib.sh
. "$here/agent-rules-lib.sh" || exit 0

input="$(cat)"
command -v jq >/dev/null 2>&1 || exit 0
source_kind="$(ar_json_field "$input" '.source // "startup"')"

if [ $inject -eq 1 ]; then
  root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
  core="$here/../core/CORE.md"
  if [ -f "$core" ] && ! grep -q 'agent-rules:core:begin' "$root/AGENTS.md" 2>/dev/null; then
    printf 'Regeln dieses Projekts (agent-rules v3, Kern):\n\n'
    cat "$core"
  fi
fi

[ "$source_kind" = "startup" ] || exit 0
sid="$(ar_json_field "$input" '.session_id // empty')"
[ -n "$sid" ] || exit 0
git rev-parse --verify -q HEAD >/dev/null 2>&1 || exit 0
dir="$(ar_state_dir)" || exit 0
mkdir -p "$dir" || exit 0
head="$(git rev-parse HEAD)"
hash="$(ar_content_hash "$head")" || exit 0
printf '%s\n%s\n' "$head" "$hash" > "$dir/$sid" 2>/dev/null || true
exit 0

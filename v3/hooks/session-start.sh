#!/usr/bin/env bash
# agent-rules v3 — SessionStart-Hook (nur Quelle "startup"; DESIGN §5.2)
#
# Merkt sich zu Beginn einer Session HEAD und den Inhalts-Hash des Arbeitsbaums, damit
# stop-check.sh erkennt, ob in dieser Session etwas geändert wurde. Führt keinen check aus.
# Fehler hier halten nie etwas auf: Exit 0 in jedem Fall.

set -u
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=agent-rules-lib.sh
. "$here/agent-rules-lib.sh" || exit 0

input="$(cat)"
command -v jq >/dev/null 2>&1 || exit 0
source_kind="$(ar_json_field "$input" '.source // "startup"')"
[ "$source_kind" = "startup" ] || exit 0
sid="$(ar_json_field "$input" '.session_id // empty')"
[ -n "$sid" ] || exit 0

git rev-parse --verify -q HEAD >/dev/null || exit 0
dir="$(ar_state_dir)" || exit 0
mkdir -p "$dir" || exit 0
head="$(git rev-parse HEAD)"
hash="$(ar_content_hash "$head")" || exit 0
printf '%s\n%s\n' "$head" "$hash" > "$dir/$sid" 2>/dev/null || true
exit 0

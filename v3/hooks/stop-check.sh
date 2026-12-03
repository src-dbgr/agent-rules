#!/usr/bin/env bash
# agent-rules v3 — Stop-Hook (DESIGN §5.2)
#
# Erste zutreffende Zeile gilt:
#   stop_hook_active gesetzt                         → durchlassen
#   kein Eintrag von session-start.sh                → durchlassen (Log)
#   Inhalts-Hash gegenüber Start unverändert          → durchlassen
#   kein check in .agent-rules.json                  → durchlassen
#   check grün innerhalb check_timeout_s             → durchlassen
#   check rot, Zeitüberschreitung, Werkzeug fehlt    → Exit 2 mit Ausgabe (einmal)
#   Fehler im Hook selbst                            → durchlassen (Log), nie festhalten
#
# Wie der Agent auf den Block reagiert, regelt Kern §Hooks und Berechtigungen.
# Das ist ein Hindernis, kein Beweis; den Beweis liefert CI.

set -u
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=agent-rules-lib.sh
. "$here/agent-rules-lib.sh" || exit 0

log() {
  local d; d="$(ar_state_dir 2>/dev/null)" || return 0
  mkdir -p "$d" 2>/dev/null && printf '%s stop-check: %s\n' "$(date -u +%FT%TZ)" "$*" >> "$d/stop-check.log" 2>/dev/null
  return 0
}
trap 'log "interner Fehler in Zeile $LINENO — durchgelassen"; exit 0' ERR

input="$(cat)"
command -v jq >/dev/null 2>&1 || { log "jq fehlt — Hook inaktiv"; exit 0; }

[ "$(ar_json_field "$input" '.stop_hook_active // false')" = "true" ] && exit 0

sid="$(ar_json_field "$input" '.session_id // empty')"
dir="$(ar_state_dir)" || exit 0
rec="$dir/${sid:-none}"
if [ -z "$sid" ] || [ ! -f "$rec" ]; then log "kein Start-Eintrag für Session ${sid:-?}"; exit 0; fi

start_head="$(sed -n 1p "$rec")"; start_hash="$(sed -n 2p "$rec")"
git cat-file -e "$start_head^{commit}" 2>/dev/null || { log "Start-HEAD unbekannt"; exit 0; }
now_hash="$(ar_content_hash "$start_head")"
[ "$now_hash" = "$start_hash" ] && exit 0

root="$(git rev-parse --show-toplevel)"
cfg="$root/.agent-rules.json"
[ -f "$cfg" ] || exit 0
check="$(jq -r '.check // empty' "$cfg")"
[ -n "$check" ] || exit 0
timeout_s="$(jq -r '.check_timeout_s // 300' "$cfg")"

out="$dir/check-output.txt"
rc=0
(cd "$root" && perl -e 'alarm shift; exec @ARGV' "$timeout_s" bash -c "$check") > "$out" 2>&1 || rc=$?

[ $rc -eq 0 ] && exit 0

case $rc in
  142) reason="nicht gelaufen: Zeitüberschreitung nach ${timeout_s} s" ;;
  126|127) reason="nicht gelaufen: Befehl oder Werkzeug fehlt (Exit $rc)" ;;
  *) reason="gescheitert (Exit $rc)" ;;
esac
{
  printf 'agent-rules stop-check: In dieser Session wurden Dateien geändert, und `check` ist %s.\n' "$reason"
  printf 'Befehl: %s\n' "$check"
  printf -- '--- letzte Zeilen der Ausgabe ---\n'
  tail -n 40 "$out"
  printf -- '---\nWeiter nach Kern §Hooks und Berechtigungen und §Endzustände: beheben, oder als nicht fertig / nicht geprüft berichten. Zeigt check nur Fehler aus der Ausgangslage, besteht er.\n'
} >&2
exit 2

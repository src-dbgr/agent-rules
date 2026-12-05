#!/usr/bin/env bash
# agent-rules v3 — Stop- und TaskCompleted-Hook (DESIGN §5.2)
#
# TaskCompleted (Agent Teams): check muss bestehen; höchstens zwei Blocks je Aufgabe.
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
dir="$(ar_state_dir)" || exit 0
event="$(ar_json_field "$input" '.hook_event_name // "Stop"')"

if [ "$event" = "TaskCompleted" ]; then
  # Agent-Team: Aufgabe erst abschließen, wenn check besteht; höchstens zweimal je Aufgabe blocken.
  tid="$(ar_json_field "$input" '.task_id // empty' | tr -c 'A-Za-z0-9_.-' '_')"
  [ -n "$tid" ] || exit 0
  mkdir -p "$dir"
  n="$(cat "$dir/task-$tid" 2>/dev/null || echo 0)"
  if [ "$n" -ge 2 ]; then log "Aufgabe $tid nach zwei Blocks durchgelassen"; exit 0; fi
else
  [ "$(ar_json_field "$input" '.stop_hook_active // false')" = "true" ] && exit 0
  sid="$(ar_json_field "$input" '.session_id // empty')"
  rec="$dir/${sid:-none}"
  if [ -z "$sid" ] || [ ! -f "$rec" ]; then log "kein Start-Eintrag für Session ${sid:-?}"; exit 0; fi
  start_head="$(sed -n 1p "$rec")"; start_hash="$(sed -n 2p "$rec")"
  git cat-file -e "$start_head^{commit}" 2>/dev/null || { log "Start-HEAD unbekannt"; exit 0; }
  now_hash="$(ar_content_hash "$start_head")"
  [ "$now_hash" = "$start_hash" ] && exit 0
fi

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
if [ "$event" = "TaskCompleted" ]; then echo $(( n + 1 )) > "$dir/task-$tid"; fi

case $rc in
  142) reason="nicht gelaufen: Zeitüberschreitung nach ${timeout_s} s" ;;
  126|127) reason="nicht gelaufen: Befehl oder Werkzeug fehlt (Exit $rc)" ;;
  *) reason="gescheitert (Exit $rc)" ;;
esac
{
  if [ "$event" = "TaskCompleted" ]; then
    printf 'agent-rules task-check: Die Aufgabe ist erst erledigt, wenn `check` besteht; er ist %s.\n' "$reason"
  else
    printf 'agent-rules stop-check: In dieser Session wurden Dateien geändert, und `check` ist %s.\n' "$reason"
  fi
  printf 'Befehl: %s\n' "$check"
  printf -- '--- letzte Zeilen der Ausgabe ---\n'
  tail -n 40 "$out"
  printf -- '---\nWeiter nach Kern §Hooks und Berechtigungen und §Endzustände: beheben, oder als nicht fertig / nicht geprüft berichten. Zeigt check nur Fehler aus der Ausgangslage, besteht er.\n'
} >&2
exit 2

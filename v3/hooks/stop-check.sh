#!/usr/bin/env bash
# agent-rules v3 — Stop- und TaskCompleted-Hook (DESIGN §5.2)
#
# TaskCompleted: nur in Agent-Teams (teammate_name) und nur bei geändertem Arbeitsbaum;
# höchstens zwei Blocks je Session und Aufgabe, der Zähler fällt bei Grün weg.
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
trap 'log "internal error at line $LINENO — let through"; exit 0' ERR

input="$(cat)"
command -v jq >/dev/null 2>&1 || { log "jq missing — hook inactive"; exit 0; }
ar_plugin_shadowed && exit 0
dir="$(ar_state_dir)" || exit 0
mkdir -p "$dir"
event="$(ar_json_field "$input" '.hook_event_name // "Stop"')"
sid="$(ar_json_field "$input" '.session_id // empty' | tr -cd 'A-Za-z0-9_.-')"

if [ "$event" = "TaskCompleted" ]; then
  # Nur in Agent-Teams (teammate_name gesetzt); normale Aufgabenlisten bleiben unberührt.
  [ -n "$(ar_json_field "$input" '.teammate_name // empty')" ] || exit 0
  tid="$(ar_json_field "$input" '.task_id // empty' | tr -cd 'A-Za-z0-9_.-')"
  [ -n "$tid" ] || exit 0
  key="${sid:-none}-$tid"
  # Nur wenn der gemeinsame Arbeitsbaum geändert ist (Teammates committen nicht).
  [ -n "$(git -C "$(git rev-parse --show-toplevel)" status --porcelain -- . ':(exclude)PLAN.md' ':(exclude)PROGRESS.md' ':(exclude)tmp')" ] || exit 0
  n="$(cat "$dir/task-$key" 2>/dev/null || echo 0)"
  if [ "$n" -ge 2 ]; then log "task $key let through after two blocks"; exit 0; fi
  out="$dir/check-output-task-$key.txt"
else
  [ "$(ar_json_field "$input" '.stop_hook_active // false')" = "true" ] && exit 0
  rec="$dir/${sid:-none}"
  if [ -z "$sid" ] || [ ! -f "$rec" ]; then log "no start record for session ${sid:-?}"; exit 0; fi
  start_head="$(sed -n 1p "$rec")"; start_hash="$(sed -n 2p "$rec")"
  git cat-file -e "$start_head^{commit}" 2>/dev/null || { log "start HEAD unknown"; exit 0; }
  now_hash="$(ar_content_hash "$start_head")"
  [ "$now_hash" = "$start_hash" ] && exit 0
  out="$dir/check-output-$sid.txt"
fi

root="$(git rev-parse --show-toplevel)"
cfg="$root/.agent-rules.json"
[ -f "$cfg" ] || exit 0
check="$(jq -r '.check // empty' "$cfg")"
[ -n "$check" ] || exit 0
timeout_s="$(jq -r '.check_timeout_s // 300' "$cfg")"

rc=0
(cd "$root" && perl -e 'alarm shift; exec @ARGV' "$timeout_s" bash -c "$check") > "$out" 2>&1 || rc=$?

if [ $rc -eq 0 ]; then
  [ "$event" = "TaskCompleted" ] && rm -f "$dir/task-$key"
  exit 0
fi
if [ "$event" = "TaskCompleted" ]; then echo $(( n + 1 )) > "$dir/task-$key"; fi

case $rc in
  142) reason="did not run: timed out after ${timeout_s} s" ;;
  126|127) reason="did not run: command or tool missing (exit $rc)" ;;
  *) reason="exited with $rc" ;;
esac
{
  if [ "$event" = "TaskCompleted" ]; then
    printf 'agent-rules task-check: the shared working tree has changed, and `check` %s (at most two such reports per task).\n' "$reason"
  else
    printf 'agent-rules stop-check: files were changed in this session, and `check` %s.\n' "$reason"
  fi
  printf 'Command: %s\n' "$check"
  printf -- '--- last lines of output ---\n'
  tail -n 40 "$out"
  printf -- '---\nContinue per core, "Hooks and permissions": if you changed files in this run, this is a check result — judge it by the core terms (*passes* against the baseline), then step 5 and end states; otherwise only report it and finish again.\n'
} >&2
exit 2

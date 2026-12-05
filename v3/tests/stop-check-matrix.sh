#!/usr/bin/env bash
# agent-rules v3 — decision-matrix test for v3/hooks/stop-check.sh
#
#   bash v3/tests/stop-check-matrix.sh
#
# Runs the hook for every combination of its inputs and compares the exit code (and the
# TaskCompleted block counter) with an independent oracle written from DESIGN §5.2:
#
#   Stop:          stop_hook_active → 0; no start record → 0; tree unchanged since start → 0;
#                  no .agent-rules.json or no check → 0; check passes → 0; otherwise → 2.
#   TaskCompleted: no teammate_name → 0; no task_id → 0; shared tree clean → 0;
#                  two earlier blocks for (session, task) → 0; no config/check → 0;
#                  check passes → 0 and counter removed; otherwise → 2 and counter + 1.
#
# Runs only in throwaway repositories under $TMPDIR. Exit 0 = every combination as expected.

set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
H="$here/hooks"
pass=0; fail=0
work="$(mktemp -d "${TMPDIR:-/tmp}/agent-rules-v3-matrix.XXXXXX")"
trap 'rm -rf "$work"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
command -v jq >/dev/null 2>&1 || { echo "jq missing — matrix not run (counts as failure)"; exit 1; }

repo="$work/r"
git init -q -b main "$repo" && cd "$repo"
git config user.name t && git config user.email t@example.invalid
echo a > a.txt && printf 'tmp/\n' > .gitignore
git add -A && git commit -q -m init
state="$(git rev-parse --absolute-git-dir)/agent-rules/session"

# config variants: none | nocheck | green | red | timeout | missing
set_cfg() {
  rm -f .agent-rules.json
  case "$1" in
    none) ;;
    nocheck) printf '{ "rules_version": "3.0.0" }\n' > .agent-rules.json ;;
    green)   printf '{ "rules_version": "3.0.0", "check": "true" }\n' > .agent-rules.json ;;
    red)     printf '{ "rules_version": "3.0.0", "check": "false" }\n' > .agent-rules.json ;;
    timeout) printf '{ "rules_version": "3.0.0", "check": "sleep 3", "check_timeout_s": 1 }\n' > .agent-rules.json ;;
    missing) printf '{ "rules_version": "3.0.0", "check": "no-such-tool-xyz" }\n' > .agent-rules.json ;;
  esac
}
# The config file itself must not count as a change: keep it ignored.
printf 'tmp/\n.agent-rules.json\n' > .gitignore && git add .gitignore && git commit -q -m ignore

reset_tree() { git checkout -q -- . ; git clean -qfdx -e .agent-rules.json >/dev/null; }
check(){ [ "$1" = "$2" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: $3 — expected $1, got $2"; }; }

n=0
# ---------------------------------------------------------------- Stop
for active in false true; do
 for record in yes no; do
  for changed in no yes; do
   for cfg in none nocheck green red timeout missing; do
    n=$((n+1)); sid="s$n"; reset_tree; rm -rf "$state"; set_cfg "$cfg"
    [ "$record" = yes ] && printf '{"session_id":"%s","source":"startup"}' "$sid" | bash "$H/session-start.sh"
    [ "$changed" = yes ] && echo change >> a.txt
    rc=0; printf '{"hook_event_name":"Stop","session_id":"%s","stop_hook_active":%s}' "$sid" "$active" \
      | bash "$H/stop-check.sh" >/dev/null 2>&1 || rc=$?
    exp=2
    if [ "$active" = true ] || [ "$record" = no ] || [ "$changed" = no ] \
       || [ "$cfg" = none ] || [ "$cfg" = nocheck ] || [ "$cfg" = green ]; then exp=0; fi
    check "$exp" "$rc" "Stop active=$active record=$record changed=$changed cfg=$cfg"
   done
  done
 done
done

# ---------------------------------------------------------------- TaskCompleted
for teammate in yes no; do
 for tid in yes no; do
  for dirty in no yes; do
   for cfg in none nocheck green red timeout missing; do
    for prior in 0 1 2; do
     n=$((n+1)); sid="t$n"; reset_tree; rm -rf "$state"; mkdir -p "$state"; set_cfg "$cfg"
     [ "$dirty" = yes ] && echo change >> a.txt
     [ "$prior" -gt 0 ] && echo "$prior" > "$state/task-$sid-7"
     tm=''; [ "$teammate" = yes ] && tm=',"teammate_name":"dev"'
     ti=''; [ "$tid" = yes ] && ti=',"task_id":"7"'
     rc=0; printf '{"hook_event_name":"TaskCompleted","session_id":"%s"%s%s}' "$sid" "$tm" "$ti" \
       | bash "$H/stop-check.sh" >/dev/null 2>&1 || rc=$?
     exp=2; exp_counter="$((prior+1))"
     if [ "$teammate" = no ] || [ "$tid" = no ] || [ "$dirty" = no ] || [ "$prior" -ge 2 ] \
        || [ "$cfg" = none ] || [ "$cfg" = nocheck ]; then
       exp=0; exp_counter="$prior"
     elif [ "$cfg" = green ]; then
       exp=0; exp_counter=0
     fi
     label="TaskCompleted teammate=$teammate task_id=$tid dirty=$dirty cfg=$cfg prior=$prior"
     check "$exp" "$rc" "$label"
     got_counter="$(cat "$state/task-$sid-7" 2>/dev/null || echo 0)"
     check "$exp_counter" "$got_counter" "$label (counter)"
    done
   done
  done
 done
done

echo "stop-check matrix: $pass passed, $fail failed ($n combinations)"
[ $fail -eq 0 ]

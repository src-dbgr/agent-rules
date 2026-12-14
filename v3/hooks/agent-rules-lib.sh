#!/usr/bin/env bash
# agent-rules v3 — shared functions for session-start.sh and stop-check.sh (DESIGN §5.2)
# Loaded via "source". Compatible with bash 3.2.

# Directory for session data (per worktree, unversioned, not touched by hooks)
ar_state_dir() {
  local gd
  gd="$(git rev-parse --absolute-git-dir 2>/dev/null)" || return 1
  printf '%s/agent-rules/session\n' "$gd"
}

ar_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d' ' -f1
  else shasum -a 256 | cut -d' ' -f1; fi
}

# Content hash of the working tree against <base-commit>, excluding PLAN.md, PROGRESS.md and tmp/.
# Covers committed, staged and unstaged changes as well as untracked files.
ar_content_hash() {
  local base="$1" f root
  root="$(git rev-parse --show-toplevel)" || return 1
  {
    git -C "$root" diff --binary "$base" -- . ':(exclude)PLAN.md' ':(exclude)PROGRESS.md' ':(exclude)tmp'
    git -C "$root" ls-files --others --exclude-standard -z -- . \
        ':(exclude)PLAN.md' ':(exclude)PROGRESS.md' ':(exclude)tmp' |
      while IFS= read -r -d '' f; do
        printf 'U %s\n' "$f"
        [ -f "$root/$f" ] && cat "$root/$f"
      done
  } | ar_sha256
}

ar_json_field() {  # ar_json_field <json> <jq-filter>
  printf '%s' "$1" | jq -r "$2" 2>/dev/null
}

# Branch note of a branch: <git common dir>/agent-rules/branch/<branch>/ (core, terms).
ar_note_dir() {  # ar_note_dir [branch]
  local gd b="${1:-}"
  gd="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" ||
    gd="$(cd "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd)" || return 1
  [ -n "$b" ] || b="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || return 1
  [ -n "$b" ] && [ "$b" != "HEAD" ] || return 1
  printf '%s/agent-rules/branch/%s\n' "$gd" "$b"
}

# Run a shell command in the repository root with a timeout; output to <outfile>.
# Prints the exit code. 142 = timed out, 126/127 = tool missing.
ar_run_timed() {  # ar_run_timed <timeout_s> <outfile> <command>
  local rc=0 root
  root="$(git rev-parse --show-toplevel)" || return 1
  (cd "$root" && perl -e 'alarm shift; exec @ARGV' "$1" bash -c "$3") > "$2" 2>&1 || rc=$?
  printf '%s\n' "$rc"
}

# Verdict word for an exit code: passes | did-not-run | failed
ar_rc_verdict() {
  case "$1" in
    0) echo passes ;;
    142|126|127) echo did-not-run ;;
    *) echo failed ;;
  esac
}

# Error-like lines of <out> that do not appear in <baseline> (normalised: no ANSI colours,
# durations or trailing blanks). Empty output = no new error lines.
ar_norm() {
  [ -f "$1" ] || return 0
  perl -pe 's/\e\[[0-9;]*[A-Za-z]//g; s/\b\d[\d.]*\s*m?s\b//g; s/[ \t\r]+$//' "$1"
}
ar_new_errors() {  # ar_new_errors <out> <baseline>
  local b; b="$(mktemp)"
  ar_norm "$2" | sort -u > "$b"
  ar_norm "$1" | grep -iE 'error|fail|panic|exception|✗|✖' | sort -u | comm -23 - "$b"
  rm -f "$b"
}

# The end state the agent wrote in its last reply ("End state: <name>"), if any.
ar_last_claim() {  # ar_last_claim <hook input json>
  local msg tp
  msg="$(ar_json_field "$1" '.last_assistant_message // empty')"
  if [ -z "$msg" ]; then
    tp="$(ar_json_field "$1" '.transcript_path // empty')"
    [ -n "$tp" ] && [ -f "$tp" ] &&
      msg="$(tail -n 400 "$tp" | jq -rs '[.[] | select(.type == "assistant") | (.message.content // [])
              | if type == "array" then (map(select(.type == "text") | .text) | join("\n")) else tostring end
              | select(length > 0)] | last // ""' 2>/dev/null)"
  fi
  printf '%s' "$msg" | sed -n 's/.*End state:[[:space:]]*\**\([a-z][a-z ]*[a-z]\).*/\1/p' | tail -1
}

# The plugin hook steps back when the same hooks were placed in the project by install.sh and
# are registered in .claude/settings.json (no double runs).
ar_plugin_shadowed() {
  [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] || return 1
  case "$(cd "$(dirname "${BASH_SOURCE[1]:-$0}")" && pwd)" in "$CLAUDE_PLUGIN_ROOT"*) ;; *) return 1 ;; esac
  local root; root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
  [ -f "$root/.claude/hooks/agent-rules-stop-check.sh" ] &&
    grep -q 'agent-rules-stop-check.sh' "$root/.claude/settings.json" 2>/dev/null
}

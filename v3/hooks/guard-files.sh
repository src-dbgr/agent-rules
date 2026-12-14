#!/usr/bin/env bash
# agent-rules v3 — guard-files.sh: Claude Code PreToolUse hook for Edit, Write, MultiEdit and
# NotebookEdit (DESIGN §5.3)
#
# The gates must not be changed by the agent they check (core, "Only when ordered": changing
# installed hooks or .agent-rules.json). Blocks writes to:
#   .githooks/**, .claude/hooks/agent-rules-*, .claude/agent-rules/**, .agent-rules.json
#   .claude/settings*.json when the edit touches hooks, agent-rules or disableAllHooks
# The user makes such changes themselves (or reruns install.sh). Shell writes (sed -i, >, mv …)
# are caught by guard-git.sh as far as a pattern check can.
# Compatible with bash 3.2.

set -u
input="$(cat)"
block() {
  printf 'agent-rules guard-files: %s\n' "$1" >&2
  printf 'The gates are not changed by the agent they check (core, "Only when ordered"). Name the exact change under "Open items"; the user makes it or reruns install.sh.\n' >&2
  exit 2
}
trap 'printf "agent-rules guard-files: internal error at line %s — blocked to be safe\n" "$LINENO" >&2; exit 2' ERR

# The plugin hook steps back when the same check was placed in the project by install.sh.
if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ]; then
  case "$(cd "$(dirname "$0")" && pwd)" in
    "$CLAUDE_PLUGIN_ROOT"*)
      [ -f "${CLAUDE_PROJECT_DIR:-.}/.claude/hooks/agent-rules-guard-files.sh" ] &&
        grep -q 'agent-rules-guard-files.sh' "${CLAUDE_PROJECT_DIR:-.}/.claude/settings.json" 2>/dev/null && exit 0 ;;
  esac
fi

if command -v jq >/dev/null 2>&1; then
  path="$(printf '%s' "$input" | jq -r '.tool_input.file_path // .tool_input.notebook_path // ""')"
  text="$(printf '%s' "$input" | jq -r '[.tool_input.content, .tool_input.old_string, .tool_input.new_string,
            (.tool_input.edits // [] | .[] | .old_string, .new_string), .tool_input.new_source] | map(select(. != null)) | join("\n")')"
  cwd="$(printf '%s' "$input" | jq -r '.cwd // ""')"
else
  # Without jq: judge the raw text (more false alarms, never less protection)
  path="$input"; text="$input"; cwd=""
fi
[ -n "$path" ] || exit 0

{ [ -n "$cwd" ] && [ -d "$cwd" ]; } || cwd="$(pwd)"
case "$path" in /*) abs="$path" ;; *) abs="$cwd/$path" ;; esac
# Path relative to the repository that contains it (the file may not exist yet)
d="$(dirname "$abs")"
while [ ! -d "$d" ] && [ "$d" != "/" ]; do d="$(dirname "$d")"; done
top="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null || true)"
if [ -n "$top" ]; then
  top="$(cd "$top" && pwd -P)"
  dabs="$(cd "$d" && pwd -P)${abs#"$d"}"
  rel="${dabs#"$top"/}"
else
  rel="$abs"
fi

case "/$rel" in
  */.githooks/*) block "$rel is an installed git hook." ;;
  */.claude/hooks/agent-rules-*) block "$rel is an installed agent-rules hook." ;;
  */.claude/agent-rules/*) block "$rel belongs to the installed agent-rules helper." ;;
  */.agent-rules.json) block ".agent-rules.json holds the project's checks and protected branches." ;;
  */.claude/settings.json|*/.claude/settings.local.json)
    if printf '%s' "$text" | grep -qiE '"hooks"|agent-rules|disableAllHooks|PreToolUse|"Stop"|SessionStart'; then
      block "this edit of $rel touches hook entries."
    fi ;;
esac
exit 0

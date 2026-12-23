#!/usr/bin/env bash
# agent-rules v3 — install.sh (DESIGN §8)
#
#   bash v3/install.sh <project dir> [--force] [--hooks-only | --git-only] [--check "<command>"]
#
# Sets up in the target project:
#   core            between markers in AGENTS.md; @AGENTS.md in CLAUDE.md if needed
#   git hooks       .githooks/pre-push, .githooks/pre-commit  + core.hooksPath = .githooks
#   Claude Code     .claude/hooks/ (guard-git, guard-files, session-start, stop-check), entries in
#                   .claude/settings.json; .claude/agent-rules/ar (workflow helper);
#                   .claude/agents/reviewer.md; .claude/skills/*
#   manifest        .claude/agent-rules/manifest (version and hashes of every installed file;
#                   session-start.sh reports drift)
#   configuration   .agent-rules.json (only if absent), tmp/ in .gitignore
#
# --hooks-only sets up only the git and Claude Code hooks (e.g. for v2 projects).
# --git-only sets up only the git hooks — matching the plugin (/plugin install agent-rules@agent-rules),
#   which brings the core, skills, reviewer and Claude Code hooks itself.
# Overwrites nothing foreign without --force: a different core.hooksPath or differing hook,
# agent or skill files abort the run. Reports at the end what was not set up.

set -euo pipefail

src="$(cd "$(dirname "$0")" && pwd)"
target=""; force=0; hooks_only=0; git_only=0; check_cmd=""
while [ $# -gt 0 ]; do
  case "$1" in
    --force) force=1 ;;
    --hooks-only) hooks_only=1 ;;
    --git-only) git_only=1; hooks_only=1 ;;
    --check) [ $# -ge 2 ] || { echo "install: --check needs a command" >&2; exit 64; }; shift; check_cmd="$1" ;;
    -*) echo "install: unknown option $1" >&2; exit 64 ;;
    *) target="$1" ;;
  esac
  shift
done
[ -n "$target" ] || { echo "Usage: bash v3/install.sh <project dir> [--force] [--hooks-only | --git-only] [--check \"<command>\"]" >&2; exit 64; }
target="$(cd "$target" && pwd)"
git -C "$target" rev-parse --show-toplevel >/dev/null 2>&1 \
  || { echo "install: $target is not a git repository" >&2; exit 1; }
target="$(git -C "$target" rev-parse --show-toplevel)"

missing=(); warnings=()
note() { missing+=("$1"); }
warn() { warnings+=("$1"); }
die()  { echo "install: $*" >&2; exit 1; }

version="$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$src/.claude-plugin/plugin.json" | head -1)"
manifest="$target/.claude/agent-rules/manifest"
placed=()
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

# Our earlier installs are recognised by the manifest: those files may be updated without --force.
ours() {  # ours <target file>: true if the manifest lists it with its current hash
  local f="${1#"$target"/}" sum
  [ -f "$manifest" ] || return 1
  sum="$(sha "$1" 2>/dev/null)"
  grep -qxF "$sum  $f" "$manifest"
}

# Copies without silently overwriting foreign files
place() {  # place <source> <target> [mode]
  local s="$1" d="$2" m="${3:-}"
  if [ -f "$d" ] && ! cmp -s "$s" "$d" && [ $force -eq 0 ] && ! ours "$d"; then
    die "$d exists with different content; overwrite with --force."
  fi
  mkdir -p "$(dirname "$d")"; cp "$s" "$d"
  [ -n "$m" ] && chmod "$m" "$d"
  placed+=("${d#"$target"/}")
  return 0
}

# --- git hooks ---------------------------------------------------------------------------
current="$(git -C "$target" config --local --get core.hooksPath || true)"
if [ -n "$current" ] && [ "$current" != ".githooks" ] && [ $force -eq 0 ]; then
  die "core.hooksPath is already \"$current\" (e.g. husky). Not overwritten; force with --force or chain the hooks there."
fi
gitdir="$(git -C "$target" rev-parse --git-common-dir)"
case "$gitdir" in /*) ;; *) gitdir="$target/$gitdir" ;; esac
# The user runs install.sh: the gates it installs count as accepted for new branch notes
# (ar keeps the accepted states in .git/agent-rules/gates; notes that exist keep theirs).
rm -f "$gitdir/agent-rules/gates"
for h in pre-push pre-commit; do
  if [ -z "$current" ] && [ -x "$gitdir/hooks/$h" ] && [ $force -eq 0 ]; then
    die "$gitdir/hooks/$h exists and would be disabled by core.hooksPath. Force with --force or chain it first."
  fi
done
for h in pre-push pre-commit; do place "$src/git-hooks/$h" "$target/.githooks/$h" +x; done
git -C "$target" config --local core.hooksPath .githooks

# --- configuration -----------------------------------------------------------------------
cfg="$target/.agent-rules.json"
if [ ! -f "$cfg" ]; then
  # Push and pull request by default only where there is a remote; a local repository stays local.
  dl=false; [ -z "$(git -C "$target" remote)" ] || dl=true
  if command -v jq >/dev/null 2>&1; then
    jq -n --argjson dl "$dl" --arg c "$check_cmd" \
      --arg v "$version" '{rules_version:$v, check_timeout_s:300, protected_branches:["main","master"],
        deliver:{push:$dl, pull_request:$dl}}
       + (if $c == "" then {} else {check:$c} end)' > "$cfg"
  else
    printf '{\n  "rules_version": "%s",\n  "check_timeout_s": 300,\n  "protected_branches": ["main", "master"],\n  "deliver": { "push": %s, "pull_request": %s }\n}\n' "$version" "$dl" "$dl" > "$cfg"
    [ -n "$check_cmd" ] && note "jq missing: --check not written to .agent-rules.json"
  fi
fi

# --- Claude Code hooks -------------------------------------------------------------------
if [ $git_only -eq 0 ]; then
place "$src/hooks/guard-git.sh"      "$target/.claude/hooks/agent-rules-guard-git.sh" +x
place "$src/hooks/guard-files.sh"    "$target/.claude/hooks/agent-rules-guard-files.sh" +x
place "$src/bin/ar"                  "$target/.claude/agent-rules/ar" +x
place "$src/hooks/agent-rules-lib.sh" "$target/.claude/hooks/agent-rules-lib.sh"
place "$src/hooks/session-start.sh"  "$target/.claude/hooks/agent-rules-session-start.sh" +x
place "$src/hooks/stop-check.sh"     "$target/.claude/hooks/agent-rules-stop-check.sh" +x

settings="$target/.claude/settings.json"
hp='"$CLAUDE_PROJECT_DIR"/.claude/hooks'
if command -v jq >/dev/null 2>&1; then
  [ -f "$settings" ] || echo '{}' > "$settings"
  cto="$(jq -r '.check_timeout_s // 300' "$cfg" 2>/dev/null || echo 300)"
  case "$cto" in ''|*[!0-9]*) warn "check_timeout_s in .agent-rules.json is not a whole number; using 300"; cto=300 ;; esac
  stop_timeout="$(( cto + 60 ))"
  tmpf="$(mktemp)"
  jq --arg guard "$hp/agent-rules-guard-git.sh" \
     --arg gfiles "$hp/agent-rules-guard-files.sh" \
     --arg start "$hp/agent-rules-session-start.sh" \
     --arg stop  "$hp/agent-rules-stop-check.sh" \
     --argjson to "$stop_timeout" '
    def has_cmd($ev; $c): any(.hooks[$ev][]?; any(.hooks[]?; .command == $c));
    .hooks //= {} |
    (if has_cmd("PreToolUse"; $guard) then . else
      .hooks.PreToolUse += [{"matcher":"Bash","hooks":[{"type":"command","command":$guard}]}] end) |
    (if has_cmd("PreToolUse"; $gfiles) then . else
      .hooks.PreToolUse += [{"matcher":"Edit|Write|MultiEdit|NotebookEdit","hooks":[{"type":"command","command":$gfiles}]}] end) |
    (if has_cmd("SessionStart"; $start) then . else
      .hooks.SessionStart += [{"hooks":[{"type":"command","command":$start}]}] end) |
    # 3.0.x registered SessionStart for "startup" only, so /clear lost the stop check: drop that matcher.
    .hooks.SessionStart |= map(if .matcher == "startup" and any(.hooks[]?; .command == $start) then del(.matcher) else . end) |
    (if has_cmd("Stop"; $stop) then . else
      .hooks.Stop += [{"hooks":[{"type":"command","command":$stop,"timeout":$to}]}] end) |
    (if has_cmd("TaskCompleted"; $stop) then . else
      .hooks.TaskCompleted += [{"hooks":[{"type":"command","command":$stop,"timeout":$to}]}] end)
  ' "$settings" > "$tmpf"
  mv "$tmpf" "$settings"
else
  note "jq missing: hook entries not written to .claude/settings.json (see DESIGN §8)"
fi
fi  # git_only

# --- core, agent, skills -------------------------------------------------------------------
if [ $hooks_only -eq 0 ]; then
  place "$src/agents/reviewer.md" "$target/.claude/agents/reviewer.md"
  # Skill "klaeren" was renamed to "clarify"; remove the old copy if it is ours.
  old="$target/.claude/skills/klaeren/SKILL.md"
  if [ -f "$old" ] && grep -q '^name: klaeren$' "$old"; then
    rm -f "$old"; rmdir "$target/.claude/skills/klaeren" 2>/dev/null || true
    warn "old skill .claude/skills/klaeren removed (renamed to clarify)"
  fi
  for d in "$src"/skills/*/; do
    n="$(basename "$d")"
    place "$d/SKILL.md" "$target/.claude/skills/$n/SKILL.md"
  done

  agents="$target/AGENTS.md"
  begin='<!-- agent-rules:core:begin (v3, do not edit by hand; bash v3/install.sh updates it) -->'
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
    printf '# Project knowledge\n\n<Quirks of this project that the code does not show.>\n\n%s\n' "$block" > "$agents"
  fi
  # "Gesetzbuch v2" is the German title of the v2 rules: detect it as written in old projects.
  if grep -q '\.agent-rules/AGENTS\.md\|Gesetzbuch v2\|LAW-' "$agents"; then
    warn "AGENTS.md still contains v2 instructions (.agent-rules/AGENTS.md, LAW-…). Remove them, otherwise the rules contradict each other."
  fi

  claude="$target/CLAUDE.md"
  if [ -f "$claude" ]; then
    grep -qxF '@AGENTS.md' "$claude" || { tmpf="$(mktemp)"; { echo '@AGENTS.md'; echo; cat "$claude"; } > "$tmpf"; mv "$tmpf" "$claude"; }
  elif [ -f "$target/CLAUDE.local.md" ]; then
    printf '@AGENTS.md\n' > "$claude"
  fi
fi

# --- manifest --------------------------------------------------------------------------------
if [ $git_only -eq 0 ]; then
  mkdir -p "$(dirname "$manifest")"
  {
    echo "version $version"
    for f in ${placed[@]+"${placed[@]}"}; do printf '%s  %s\n' "$(sha "$target/$f")" "$f"; done
    # Keep entries of earlier, larger installs (e.g. a full install before --hooks-only).
    if [ -f "$manifest" ]; then
      while IFS= read -r line; do
        case "$line" in version*|"") continue ;; esac
        f="${line#*  }"
        printf '%s\n' ${placed[@]+"${placed[@]}"} | grep -qxF "$f" && continue
        [ -f "$target/$f" ] && printf '%s\n' "$line"
      done < "$manifest"
    fi
  } > "$manifest.new"
  mv "$manifest.new" "$manifest"
fi

# --- tmp/ ----------------------------------------------------------------------------------
gi="$target/.gitignore"
grep -qxF 'tmp/' "$gi" 2>/dev/null || printf '\n# agent-rules v3\ntmp/\n' >> "$gi"

# --- tools ---------------------------------------------------------------------------------
command -v gitleaks >/dev/null 2>&1 || note "gitleaks missing: pre-commit blocks every commit until it is installed"
command -v jq >/dev/null 2>&1       || note "jq missing: guard-git.sh then checks the raw hook text; stop-check.sh and session-start.sh are inactive"
command -v perl >/dev/null 2>&1     || note "perl missing: stop-check.sh cannot run check with a timeout"
[ -n "$(jq -r '.check // empty' "$cfg" 2>/dev/null)" ] || note "no check in .agent-rules.json: end state stays \"unverified\" (core, end states)"

# --- report --------------------------------------------------------------------------------
echo "agent-rules v$version installed in $target$([ $git_only -eq 1 ] && echo ' (git hooks only)' || { [ $hooks_only -eq 1 ] && echo ' (hooks only)'; })"
echo "No server layer (DESIGN §12.3): everything here can be bypassed locally."
for w in ${warnings[@]+"${warnings[@]}"}; do echo "Warning: $w"; done
if [ ${#missing[@]} -gt 0 ]; then
  echo "Not set up:"
  for m in "${missing[@]}"; do echo "  - $m"; done
  exit 3
fi

#!/usr/bin/env bash
# agent-rules v3 — gemeinsame Funktionen für session-start.sh und stop-check.sh (DESIGN §5.2)
# Wird per "source" geladen. Kompatibel mit bash 3.2.

# Verzeichnis für Sitzungsdaten (pro Worktree, unversioniert, ohne Hooks)
ar_state_dir() {
  local gd
  gd="$(git rev-parse --absolute-git-dir 2>/dev/null)" || return 1
  printf '%s/agent-rules/session\n' "$gd"
}

ar_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d' ' -f1
  else shasum -a 256 | cut -d' ' -f1; fi
}

# Inhalts-Hash des Arbeitsbaums gegenüber <basis-commit>, ohne PLAN.md, PROGRESS.md und tmp/.
# Erfasst committete, gestagte und ungestagte Änderungen sowie unversionierte Dateien.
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

# Plugin-Hook tritt zurück, wenn dieselben Hooks per install.sh im Projekt liegen und in
# .claude/settings.json registriert sind (keine Doppelläufe).
ar_plugin_shadowed() {
  [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] || return 1
  case "$(cd "$(dirname "${BASH_SOURCE[1]:-$0}")" && pwd)" in "$CLAUDE_PLUGIN_ROOT"*) ;; *) return 1 ;; esac
  local root; root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
  [ -f "$root/.claude/hooks/agent-rules-stop-check.sh" ] &&
    grep -q 'agent-rules-stop-check.sh' "$root/.claude/settings.json" 2>/dev/null
}

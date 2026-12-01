#!/usr/bin/env bash
# agent-rules v3 — install.sh (Fahrplan-Schritt 1: nur Hooks; DESIGN §8)
#
#   bash v3/install.sh <projektverzeichnis> [--force]
#
# Richtet im Zielprojekt ein:
#   .githooks/pre-push, .githooks/pre-commit  + git config core.hooksPath .githooks
#   .claude/hooks/agent-rules-guard-git.sh    + PreToolUse-Eintrag in .claude/settings.json
#   tmp/ in .gitignore, .agent-rules.json (nur falls nicht vorhanden)
#
# Überschreibt nichts Fremdes ohne --force: Ein anderes core.hooksPath oder abweichende
# Hook-Dateien führen zum Abbruch. Meldet am Ende, was nicht eingerichtet werden konnte.

set -euo pipefail

src="$(cd "$(dirname "$0")" && pwd)"
target="${1:-}"; force=0
[ "${2:-}" = "--force" ] && force=1
[ -n "$target" ] || { echo "Aufruf: bash v3/install.sh <projektverzeichnis> [--force]" >&2; exit 64; }
target="$(cd "$target" && pwd)"
git -C "$target" rev-parse --show-toplevel >/dev/null 2>&1 \
  || { echo "install: $target ist kein git-Repository" >&2; exit 1; }
target="$(git -C "$target" rev-parse --show-toplevel)"

missing=()
note() { missing+=("$1"); }
die()  { echo "install: $*" >&2; exit 1; }

# --- git-Hooks ---------------------------------------------------------------------------
current="$(git -C "$target" config --local --get core.hooksPath || true)"
if [ -n "$current" ] && [ "$current" != ".githooks" ] && [ $force -eq 0 ]; then
  die "core.hooksPath ist bereits \"$current\" (z. B. husky). Nicht überschrieben; mit --force erzwingen oder Hooks dort verketten."
fi
gitdir="$(git -C "$target" rev-parse --git-common-dir)"
case "$gitdir" in /*) ;; *) gitdir="$target/$gitdir" ;; esac
for h in pre-push pre-commit; do
  if [ -z "$current" ] && [ -x "$gitdir/hooks/$h" ] && [ $force -eq 0 ]; then
    die "$gitdir/hooks/$h existiert und würde durch core.hooksPath stillgelegt. Mit --force erzwingen oder vorher verketten."
  fi
done

mkdir -p "$target/.githooks"
for h in pre-push pre-commit; do
  dst="$target/.githooks/$h"
  if [ -f "$dst" ] && ! cmp -s "$src/git-hooks/$h" "$dst" && [ $force -eq 0 ]; then
    die "$dst existiert mit anderem Inhalt; mit --force überschreiben."
  fi
  cp "$src/git-hooks/$h" "$dst"; chmod +x "$dst"
done
git -C "$target" config --local core.hooksPath .githooks

# --- Claude-Code-Hook --------------------------------------------------------------------
mkdir -p "$target/.claude/hooks"
cp "$src/hooks/guard-git.sh" "$target/.claude/hooks/agent-rules-guard-git.sh"
chmod +x "$target/.claude/hooks/agent-rules-guard-git.sh"

settings="$target/.claude/settings.json"
hook_cmd='"$CLAUDE_PROJECT_DIR"/.claude/hooks/agent-rules-guard-git.sh'
if command -v jq >/dev/null 2>&1; then
  [ -f "$settings" ] || echo '{}' > "$settings"
  tmpf="$(mktemp)"
  jq --arg cmd "$hook_cmd" '
    .hooks //= {} | .hooks.PreToolUse //= [] |
    if any(.hooks.PreToolUse[]?; any(.hooks[]?; .command == $cmd)) then .
    else .hooks.PreToolUse += [{"matcher": "Bash", "hooks": [{"type": "command", "command": $cmd}]}]
    end' "$settings" > "$tmpf"
  mv "$tmpf" "$settings"
else
  note "jq fehlt: PreToolUse-Eintrag nicht in .claude/settings.json geschrieben (Befehl: $hook_cmd, matcher Bash)"
fi

# --- tmp/ und Konfiguration --------------------------------------------------------------
gi="$target/.gitignore"
grep -qxF 'tmp/' "$gi" 2>/dev/null || printf '\n# agent-rules v3\ntmp/\n' >> "$gi"

cfg="$target/.agent-rules.json"
if [ ! -f "$cfg" ]; then
  printf '{\n  "rules_version": "3.0.0-pre",\n  "protected_branches": ["main", "master"]\n}\n' > "$cfg"
fi

# --- Werkzeuge ---------------------------------------------------------------------------
command -v gitleaks >/dev/null 2>&1 || note "gitleaks fehlt: pre-commit blockiert jeden Commit, bis es installiert ist (brew install gitleaks)"
command -v jq >/dev/null 2>&1       || note "jq fehlt: guard-git.sh prüft dann den rohen Hook-Text und liest protected_branches nicht"

# --- Bericht ------------------------------------------------------------------------------
echo "agent-rules v3 (Hooks) installiert in $target"
echo "  .githooks/pre-push, .githooks/pre-commit  (core.hooksPath = .githooks)"
echo "  .claude/hooks/agent-rules-guard-git.sh"
echo "Keine Serverschicht (DESIGN §12.3): alles hier ist lokal umgehbar."
if [ ${#missing[@]} -gt 0 ]; then
  echo "Nicht eingerichtet:"
  for m in "${missing[@]}"; do echo "  - $m"; done
  exit 3
fi

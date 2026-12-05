# agent-rules

Executable ruleset for multi-agent software work. One core file (`AGENTS.md`)
is mandatory; modules and role cards load on demand under a counted context
budget. A gate passes only with an executed proof. SKIP (exit 2) is never PASS.

Current version **2.1.2** (model policy 1.8.0). Since **2.1.0**: a one-page
program design before production code, vertical slices with a check command
each, and human plan review only on elevated feature work. State schema stays `2.0.0`.

The normative German text below is unchanged. Read `AGENTS.md` next.

**v3 preview** (not normative yet): a single agent by default, one short core with defined
end states, enforcement through git and Claude Code hooks instead of prose, and evals that
must show v3 is at least as good as v2 before it replaces it. See `v3/` and `docs/v3/DESIGN.md`.

```bash
git clone https://github.com/src-dbgr/agent-rules.git
bash scripts/lint-lawbook.sh --all --strict
bash scripts/context-budget.sh --reading-list --class chore --node N2 --role developer
bash scripts/check-triage.sh
bash scripts/verify-proofs.sh
```

## Deutsch — Gesetzbuch

> **Version:** 2.1.2  
> **Status:** Verbindlich (normativ)

Verfassung für Multi-Agenten-Arbeit: Hierarchie, Triage, Delegation, DoD mit
ausführbaren Nachweisen. **v2** ist eine Kontext-Diät gegenüber v1.3.x.

## Was v2 ändert (Kern)

| Problem v1 | Lösung v2 |
|------------|-----------|
| Bootstrap ~2000 Zeilen / Agent | Nur `AGENTS.md` ≤200 Zeilen; Rest on-demand |
| 3 Tracks, zwei Scorings | 6 Klassen + 9 Flags, ein Verfahren |
| Handover-/Runtime-Müll | Retention + GC (`scripts/gc-sweep.sh`) |
| Branches bleiben liegen | Report + Dry-Run (`scripts/branch-hygiene.sh`) |
| SKIP zählte als PASS | Exit 2 = nicht nachgewiesen |

## Was 2.1.0 ergänzt

| 2.0.1 | 2.1.0 |
|-------|-------|
| Produktionscode kann sofort starten | Ein-Seiten-Plan zuerst; ohne bestandenen Plan kein Produktionscode |
| Kein Halt am Plan | Halt nur bei Feature plus Sicherheit, Architektur, Nebenläufigkeit, Daten oder Unumkehrbarkeit |
| Umsetzung als ein Block | Vertikale Scheiben; je Scheibe ein ausgeführtes Prüfkommando |
| 10 Tool-Calls, 120 000 Bytes Lesen | 20 Calls je Agent, 250 000 Bytes, eigener Recherche-Zuschlag |

## v3 — preview (not yet normative)

v2 (currently 2.1.2) stays in force until v3 passes the measurement in `docs/v3/DESIGN.md` §9. v3 changes the approach:

| v2 | v3 |
|----|----|
| Orchestrator delegates, 14 roles | one agent works itself; sub-agents only with a reason (`reviewer`) |
| 20 laws, node graph, ledger, budgets | one core ≤ 150 lines with terms and end states (`v3/core/CORE.md`) |
| Rules as prose, self-reported evidence | git and Claude Code hooks block force push, push to protected branches, hook bypass, secrets; stop hook checks `check` |
| Modules via reading list | Skills on demand: `clarify`, `plan-and-slice`, `diagnose`, `testing`, `deliver`, `team`, `long-task` |
| Distribution via `git clone` | Claude Code plugin via this repo's marketplace, or `v3/install.sh` |
| — | Evals: real tasks, v2 against v3 (`v3/evals/`) |

```
v3/core/CORE.md           # core (ends up in the project AGENTS.md)
v3/agents/ v3/skills/     # reviewer, seven skills
v3/.claude-plugin/        # v3 as a Claude Code plugin; marketplace: .claude-plugin/
v3/git-hooks/ v3/hooks/   # pre-push, pre-commit, guard-git, session-start, stop-check
v3/templates/             # schema and example for .agent-rules.json
v3/install.sh             # sets up everything in a project
v3/tests/run.sh           # tests in throwaway repos
v3/evals/                 # runner and classification cases
docs/v3/                  # design, consistency check
```

Try it in Claude Code as a plugin (core, skills, `reviewer`, hooks); git hooks and
project configuration are then set up by `bash v3/install.sh <project> --git-only`:

```
/plugin marketplace add src-dbgr/agent-rules
/plugin install agent-rules@agent-rules
```

Or without the plugin, everything via script (writes only into that project; `--hooks-only` leaves
the rules untouched and only adds the protective hooks, also for v2 projects):

```bash
bash v3/install.sh /path/to/project --check "npm test"
```

Do not use plugin and script at the same time (`docs/v3/DESIGN.md` §8).

There is no server layer: all locks are local and can be bypassed with `--no-verify`; only
the human may do that (core "Never").

## Schnellstart

1. Lies **`AGENTS.md`** (einzige Pflichtlektüre).
2. Triage: Klasse + Flags setzen.
3. Leseliste: `bash scripts/context-budget.sh --reading-list --class <k> --node <n> --role <r>`
4. Delegieren mit `templates/handover.md`.
5. Prüfen: `bash scripts/lint-lawbook.sh --all --strict`

Migration von v1: [`docs/migration-v1-to-v2.md`](docs/migration-v1-to-v2.md).  
Copy-paste Prompt: [`prompts/project-bootstrap-prompt.md`](prompts/project-bootstrap-prompt.md).

## Struktur

```
AGENTS.md                 # Kern (Pflicht)
modules/                  # On-demand (workflow, triage, context, lifecycle, …)
roles/                    # Eine Karte je Rolle
config/policy-defaults.json
manifest.json             # Struktur-SSoT + Leselisten
schemas/                  # State, Handover, Manifest, Policy
scripts/                  # lint, triage, gc, budget, branch-hygiene, …
templates/handover.md
docs/migration-v1-to-v2.md
docs/v3/                  # v3 preview: design, consistency check (not normative)
v3/                       # v3 preview: core, hooks, skills, installer, tests, evals
```

Alte Top-Level-Dateien (`workflow-cfg.md`, …) sind **Stubs** mit Verweis.

## Konsum im Zielprojekt

```bash
git clone https://github.com/src-dbgr/agent-rules.git .agent-rules
```

`runtime/` und `.agent-rules/` gitignorieren. Runtime ist ephemer.

v3 preview instead of a clone: `bash v3/install.sh <project>` from this repo (see above); only the
protective hooks for a v2 project: `bash v3/install.sh <project> --hooks-only`.

## Gesetze (Kurz)

20 benannte IDs (`LAW-HIERARCHY` … `LAW-OPS`) — Tabelle in `AGENTS.md`.
Details nur in den genannten Modulen (Single Source of Truth).

## Lizenz

MIT — siehe `LICENSE`. Änderungen brauchen Versions-Bump und `CHANGELOG.md`.

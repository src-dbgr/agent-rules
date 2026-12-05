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

## v3 — Vorschau (noch nicht normativ)

v2 (aktuell 2.1.2) bleibt gültig, bis v3 die Messung in `docs/v3/DESIGN.md` §9 besteht. v3 ändert den Ansatz:

| v2 | v3 |
|----|----|
| Orchestrator delegiert, 14 Rollen | ein Agent arbeitet selbst; Sub-Agenten nur mit Grund (`reviewer`) |
| 20 Gesetze, Knotengraph, Ledger, Budgets | ein Kern ≤ 150 Zeilen mit Begriffen und Endzuständen (`v3/core/CORE.md`) |
| Regeln als Prosa, selbstberichtete Nachweise | git- und Claude-Code-Hooks blockieren Force-Push, Push auf geschützte Branches, Hook-Umgehung, Geheimnisse; Stop-Hook prüft `check` |
| Module per Leseliste | Skills bei Bedarf: `clarify`, `plan-and-slice`, `diagnose`, `testing`, `deliver`, `team`, `long-task` |
| Verteilung per `git clone` | Claude-Code-Plugin über den Marketplace dieses Repos, oder `v3/install.sh` |
| — | Evals: echte Aufgaben, v2 gegen v3 (`v3/evals/`) |

```
v3/core/CORE.md           # Kern (landet in der Projekt-AGENTS.md)
v3/agents/ v3/skills/     # reviewer, sieben Skills
v3/.claude-plugin/        # v3 als Claude-Code-Plugin; Marketplace: .claude-plugin/
v3/git-hooks/ v3/hooks/   # pre-push, pre-commit, guard-git, session-start, stop-check
v3/templates/             # Schema und Beispiel für .agent-rules.json
v3/install.sh             # richtet alles in einem Projekt ein
v3/tests/run.sh           # Tests in Wegwerf-Repos
v3/evals/                 # Runner und Einstufungs-Fälle
docs/v3/                  # Design, Konsistenzprüfung
```

Ausprobieren in Claude Code als Plugin (Kern, Skills, `reviewer`, Hooks); git-Hooks und
Projektkonfiguration richtet danach `bash v3/install.sh <projekt> --git-only` ein:

```
/plugin marketplace add src-dbgr/agent-rules
/plugin install agent-rules@agent-rules
```

Oder ohne Plugin, alles per Skript (schreibt nur in dieses Projekt; `--hooks-only` lässt die
Regeln unangetastet und ergänzt nur die Schutz-Hooks, auch für v2-Projekte):

```bash
bash v3/install.sh /pfad/zum/projekt --check "npm test"
```

Plugin und Skript nicht zugleich verwenden (`docs/v3/DESIGN.md` §8).

Es gibt keine Serverschicht: Alle Sperren sind lokal und mit `--no-verify` umgehbar, das
darf nur der Mensch (Kern §Never).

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
docs/v3/                  # v3-Vorschau: Design, Konsistenzprüfung (nicht normativ)
v3/                       # v3-Vorschau: Kern, Hooks, Skills, Installer, Tests, Evals
```

Alte Top-Level-Dateien (`workflow-cfg.md`, …) sind **Stubs** mit Verweis.

## Konsum im Zielprojekt

```bash
git clone https://github.com/src-dbgr/agent-rules.git .agent-rules
```

`runtime/` und `.agent-rules/` gitignorieren. Runtime ist ephemer.

v3-Vorschau statt Klon: `bash v3/install.sh <projekt>` aus diesem Repo (siehe oben); nur die
Schutz-Hooks für ein v2-Projekt: `bash v3/install.sh <projekt> --hooks-only`.

## Gesetze (Kurz)

20 benannte IDs (`LAW-HIERARCHY` … `LAW-OPS`) — Tabelle in `AGENTS.md`.
Details nur in den genannten Modulen (Single Source of Truth).

## Lizenz

MIT — siehe `LICENSE`. Änderungen brauchen Versions-Bump und `CHANGELOG.md`.

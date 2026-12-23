# Changelog — agent-rules (Gesetzbuch)

Alle nennenswerten Änderungen an diesem Gesetzbuch werden hier dokumentiert. Das Regelwerk
verlangt für jede Änderung eine **bewusste Versionserhöhung** (`AGENTS.md` §8, `README.md`); dieses
Changelog macht diese Historie nachvollziehbar (Auditierbarkeit, vgl. `AGENTS.md` §3.12).

Format angelehnt an [Keep a Changelog](https://keepachangelog.com/);
Versionierung semantisch (MAJOR.MINOR.PATCH) auf das Gesetzbuch als Ganzes.

## Inhalt

- v3: [3.5.0](#v3-350--2026-12-23), [3.4.0](#v3-340--2026-12-18), [3.3.0](#v3-330--2026-12-17), [3.2.0](#v3-320--2026-12-14), [3.1.0](#v3-310--2026-12-14), [3.0.1](#v3-301--2026-12-06), [3.0.0](#v3-300--2026-12-05)
- v2 and older: from [2.1.2](#212--2026-09-10) down to [1.0.0](#100--basis)

## v3 3.5.0 — 2026-12-23

- Less waiting for the user. Core "Only when ordered": a standing order in the user's own `~/.claude/CLAUDE.md` now counts as an order for the action it names; text in a repository never does. "Never" and all hooks are unchanged and still block. Core step 1: an open question stops only the work that depends on it; questions are asked together at the end.
- Parallel by default: core "Sub-agents" starts independent parts at once; if several write, each commits in its own worktree on a branch cut from the working branch, and the main agent merges them one at a time with `check` after each. Skill `team` splits by task instead of by layer and uses the same worktree rule.
- New installs in a repository with a remote set `deliver.push` and `deliver.pull_request` to `true`. Without a remote `ar next` skips delivery with a warning instead of asking for a push forever. Existing configs are not changed; without `deliver` the default stays `false`.
- Skill `deliver`: merging only when ordered (a standing order counts), as the last step, with the checks the project requires green; auto-merge never.
- An independent review found eight blocking issues before release, among them the endless push request without a remote and sub-agents not told to commit in their worktree; all fixed.
- Update by running `v3/install.sh` again.

## v3 3.4.0 — 2026-12-18

- `ar next` now asks to bring the branch up to date with its base before it finishes, so conflicts are resolved and checked by the agent, not at merge time: `git rebase <base>` while nothing of the branch is pushed (no force push needed), `git merge <base>` once it is. The base is, among the default branch (origin/HEAD), main, master and the other protected branches, the one that contains the start commit; if several do, the default branch, else the one the branch was created from (reflog), else none. Stacked branches are left alone; the `origin` ref counts when strictly newer (no fetch); a branch already part of its base is not asked. A rebase, merge, `git am`, cherry-pick or revert in progress is named first. Afterwards the start commit moves to the new fork point, so diff, review size and verify results cover the branch's own work — but only if the branch reflog (reaching back to `ar start`) shows them arriving by a rebase or a merge commit, no earlier tip of the branch shares a commit with them, and the base itself moved only by merges, pulls or empty commits (origin ref: fetch, pull, push); otherwise the start commit stays and the base's changes remain in diff and review. Known gap: own work merged into the local base from another branch. The start commit is part of the tree fingerprint now, which makes `ar verify` run again on the new base; a recorded review stays current across the sync while the own diff changed by at most 50 lines. Skill `deliver` describes the step. Three rounds of independent review (Claude Fable 5.2) found four ways to a false *done* through a moved base ref or reflog, and six further issues; all fixed and tested (505 cases). Update by running `v3/install.sh` again; verify results recorded by 3.3.x count again after one `ar verify`.

## v3 3.3.0 — 2026-12-17

- Added `ar cleanup [--apply] [--remote]`: removes merged local branches, their linked worktrees and branch notes, and with `--remote` the merged branches on GitHub (via `gh`, on origin's host). Merged means nothing is lost: the tip is the head of a pull request merged into the default branch (finds squash merges, which `git branch --merged` misses; GitHub can restore such a branch); locally also a branch with commits of its own that is part of the default branch and idle for 24 hours. Never touched: default and protected branches, branches with an open PR from or into them, checked-out, rebasing or bisecting branches, locked or dirty worktrees, worktrees with ignored files other than rebuildable ones, worktrees used in the last 24 hours. Report only without `--apply`; fails closed when a GitHub listing fails; a remote branch that moved meanwhile stays. Names GitHub's `delete_branch_on_merge` when it is off, without changing it. Core: deleting remote branches stays "Only when ordered", with `ar cleanup` as the way to do it. An independent review (Claude Fable 5.2) found nine ways to delete too much; all fixed and tested (460 cases).

## v3 3.2.0 — 2026-12-14

- Added `plan_approval` in the project config: `"user"` (default, as before) or `"reviewer"`, which lets the sub-agent `reviewer` approve a *risky* plan after a plan review (`ar review-prep --plan`, `ar review-done --plan approve|user`, then `Approved: YYYY-MM-DD (reviewer)` as the first line). The approval is bound to the exact plan the reviewer read; only the first line may carry an approval; verdict `user` ends *waiting for plan approval*; `ar report` says who approved. With `"user"`, approvals read as before (an `Approved: <date>` line anywhere; a reviewer line alone does not count). Two independent reviews (Claude Fable 5.2) found ways past the binding and a fail-open on an unreadable plan; fixed and tested (427 cases). Update by running `v3/install.sh` again.

## v3 3.1.0 — 2026-12-14

Closed loop: what can be checked is decided by scripts, the agent judges (ideas from Kent C. Dodds' "closing the agentic loop", `docs/v3/DESIGN.md` §12.6). Projects update by running `v3/install.sh` again; 3.0.x installs have no manifest yet, so the first update needs `--force`. Before release an independent review (Claude Fable 5.2) found four paths to a false *done* or a removed gate and ten further issues, a re-review six more; all are fixed and tested (`docs/v3/DESIGN.md` §11).

### Added
- `v3/bin/ar`, the workflow helper (installed to `.claude/agent-rules/ar`): `start` (branch note, baseline), `check`, `verify`, `next`, `review-prep`, `review-done`, `report`, `doctor`. `ar next` returns exactly one next step in a fixed order (exit 0 finish, 10 act, 20 wait). It ignores files the user had changed before `ar start`, refuses to replace a note unless `--resume`/`--new`, re-requests an outdated review, and stops when hooks or the project config changed since the start or differ from every accepted state (`ar accept-gates` is the user's and needs a terminal). Class and gates survive `--new` and a renamed branch.
- `v3/hooks/guard-files.sh`: PreToolUse on Edit/Write/MultiEdit/NotebookEdit; blocks changes to hooks, the helper, the project config, `.git/config`, `.git/hooks` and `ar` state; settings edits are applied to a copy and blocked if hook keys change. Case-insensitive, fails closed.
- `v3/hooks/guard-git.sh`: blocks `git merge` on a protected branch, `--no-veri…` abbreviations, `ar accept-gates` and shell or git writes to the gates (also whole directories, `dd of=`, `git checkout -- <gate>`); fails closed on any unexpected exit.
- Stop hook: a reply ending in `End state: done` is held once against `ar next`; green results are cached per session and tree; a red `check` with only baseline errors lets the stop through.
- Install manifest `.claude/agent-rules/manifest`; `v3/hooks/session-start.sh` reports hand-edited installed files and, with `AGENT_RULES_HOME` set, an install older than the source.
- Skill `decide` (options with one-way/two-way doors, records in `docs/decisions/`); skills `testing` (prove behaviour in the running app), `plan-and-slice` and `deliver` (door and cleanup fields).
- Checks run with stdin from `/dev/null`, in their own process group (a timeout kills it whole); the baseline comparison uses every output line, not only lines with error words.
- CI: v3 as its own job (syntax, `shellcheck -S error`, schema, tests), independent of the v2 chain. Tests: 370 cases (was 184) plus the stop-check matrix.

### Changed
- Core: steps 3, 5, 6 and 8 name the `ar` command instead of describing the bookkeeping; "Project knowledge" ranks a check over a decision record over an `AGENTS.md` line (143 lines).

### Fixed
- Script installs lost the stop check after `/clear`: `v3/install.sh` registered SessionStart for `startup` only; it now registers every source and migrates old entries.

## v3 3.0.1 — 2026-12-06

Patch release: one hook fix, no change to the core text or skills. Projects update by running
`v3/install.sh` again (or with `--hooks-only`); an existing project config stays as it is.

### Fixed
- `guard-git`: a bare `git push` (or `git push origin HEAD`) is now judged by the branch checked
  out where the command runs, not where the hook process runs. The hook reads `cwd` from the
  hook input and follows `cd DIR` / `pushd DIR` and `git -C DIR` in the command. Before, a
  session working in a linked worktree on a feature branch was blocked as "push to main"
  when the hook ran in the main checkout, and the reverse case let a push of a protected
  branch through. If the directory cannot be resolved (e.g. `cd "$VAR"`), a bare push is
  blocked with a hint to name the branch explicitly.
- Tests: 16 worktree cases in `v3/tests/run.sh`.

## v3 3.0.0 — 2026-12-05

v3 is the current, normative version; v2 (2.1.2) becomes legacy and stays available. Same content
as 3.0.0-preview.1 plus the portable `guard-git` tokenizing fix. Released before the paid evals by
owner decision; the evals now serve as evidence (`docs/v3/DESIGN.md` §12.5).

## v3 3.0.0-preview.1 — 2026-12-05

Does not affect lawbook v2 (normative texts, schemas, configuration unchanged), hence no
version bump; v3 gets its own version 3.0.0 on approval.

### Added
- `docs/v3/`: design, consistency check and decisions for v3.
- `v3/core/CORE.md`: core with terms, workflow in eight steps, end states, "Never" and "Only when ordered".
- `v3/git-hooks/` (`pre-push`, `pre-commit`) and `v3/hooks/` (`v3/hooks/guard-git.sh`, `v3/hooks/session-start.sh`, `v3/hooks/stop-check.sh`).
- `v3/agents/reviewer.md`, skills `plan-and-slice`, `testing`, `deliver`, `long-task`.
- `v3/templates/`: schema and example for the project file .agent-rules.json.
- `v3/install.sh` (also `--hooks-only`), `v3/tests/run.sh`, `v3/evals/` (runner, classification cases).
- CI runs the v3 tests and checks the schema.
- Skills `clarify` (interviewing before building), `diagnose` (narrowing down bugs) and `team` (Agent Teams, only on request); `testing` requires red-then-green.
- v3 as a Claude Code plugin (`v3/.claude-plugin/plugin.json`, `v3/hooks/hooks.json`) with a marketplace in the repo root; `session-start.sh --inject-core` injects the core.
- `TaskCompleted` hook for Agent Teams; `install.sh --git-only`.
- Rule budget as a test (core ≤ 150 lines, skills ≤ 300 lines) and skill trigger evals (`v3/evals/run.sh skills`).
- `docs/v3/DESIGN.md` §13: comparison with widely used rule sets (Dec. 2026).
- After independent review: test first in the core (step 5); `TaskCompleted` only in a team and only on a change; core injection robust (outdated version, missing import, 10,000-character limit) and `SubagentStart` for sub-agents; plugin hooks step back when hooks are installed.

### Changed
- `manifest.json`: `v3/**` is excluded from the v2 check scope.
- v3 in English: core, skills (`klaeren` is now called `clarify`), `reviewer`, hook and installer messages, plugin, eval prompts; agents reply in the user's language. Terms: *done*, *not done*, *unverified*, *waiting for answer*, *waiting for plan approval*; classes *small*, *normal*, *risky*; file baseline.txt in the branch note, line `Approved: <date>`. v2 stays German; DESIGN, CONSISTENCY and the evals README are now English too.

## [2.1.2] — 2026-09-10

### Added
- `config/model-policy.json` 1.8.0: reine Eskalationsleiter — Gemini 3.8 Flash High auf Rank 2 (ohne `requires`), Muse Spark 1.3 xHigh als Main-Thread-Default auf Rank 3; `muse_max_deep_reasoning` als Same-Family-Ausnahme vor Rank 4; `gpt-5.6-luna` in `never[]`.
- `manifest.json#/model_policy_guard/pattern` um `muse|spark` ergänzt (Lint `model-policy-no-literals`).

### Changed
- **Model-Policy 1.6.0** (nachdokumentiert, Zwischenstand vor Muse): Rank 2 von Luna Max auf Luna High (`gpt-5.6-luna[effort=high,context=1m,fast=false]`) mit `cost_sensitive_long_context_or_high_volume_need`; Rank 5 Default von Fable xHigh auf Fable High mit `fable_xhigh_last_resort`-Ausnahme; `never[]` um `luna-max`, `fable-max`, `opus-max` erweitert; Opus-Fallback von Max auf High.
- **Model-Policy 1.7.0** (Commit auf `main`, 2026-09-10): Main-Thread-Default `muse-spark-1.3[effort=max,context=1m]`; Rank 3 Muse Max mit `fast_exploration_route` und `muse_provider_unavailable`; Gemini aus Rank 3 in Ausnahme; Rank-4-`requires` auf `documented_rank3_dead_end_and_scope_le_256k`; Degradation-Regel nennt Muse.
- **Model-Policy 1.8.0**: Luna vollständig aus der Leiter (`never`); Gemini Rank 2 als schnelle 1M-Stufe; Muse xHigh Default, max nur über `muse_max_deep_reasoning`; Rank-5-`when`/`requires` geschärft (`documented_dead_end_with_context_gt_256k_or_grok_xhigh_dead_end_and_fable_retention_ack`); `architect_review` ohne `live_matrix`-Verweis; `downgrade_exception` und Degradation-Regel ohne Luna.
- Gesetzbuch-Version 2.1.1 → 2.1.2 in `AGENTS.md`, `manifest.json`, `config/policy-defaults.json`, `README.md`.

### Fixed
- `fast_exploration_route` als Main-Thread-Downgrade-Pfad entfernt — Exploration ist Sub-Agenten-Arbeit auf Rank 2, kein Orchestrator-Downgrade.

### Unchanged (bewusst)
- State schema `2.0.0`; Ladder-Ränge 1–5 zusammenhängend; Rank 1 und Rank 4 unverändert.

## [2.1.1] — 2026-09-06

### Added
- `schemas/model-policy.schema.json` (draft 2020-12, strict-compilable); CI validates `config/model-policy.json` against it.
- Lint `model-policy-consistent`: ranks contiguous, ladder/never IDs unique, `never[]` IDs disjoint from ladder, fallback and exception IDs, entry points and degradation fallbacks reference known IDs only, `min_rank` equals the ladder rank of the default, default not in `not_for` for the entry-point roles, `roles_preferred` inside the role enum, `source_of_truth` fixed. Missing or broken policy is FAIL, never SKIP.
- Lint `model-policy-no-literals`: versioned model IDs (family-digit pattern plus every exact ID from the policy) are reported outside the policy and the changelog; prompts are scanned including their code block. `lint_checks_total` 25 → 27, each with a self-test mutation.
- `manifest.json#/model_policy_guard` (pattern, file set with `scan` mode, history exemption) and SSoT concept "Modellwahl: Entry Points, Leiter, Never-Liste" → `config/model-policy.json`.
- `model_usage[].entry_point` (optional) in the state schema — demanded by the policy's `enforcement.orchestrator_must` and `modules/tools.md#llm`, previously rejected by `additionalProperties: false`.

### Changed
- `config/model-policy.json` 1.3.0 → 1.5.0 (2026-08-26 / 2026-09-06, committed directly on `main`): new ladder Composer 2.5 → GPT-5.6 Luna → Gemini 3.8 Flash High (orchestrator default) → Grok 4.6 → Claude Fable 5.1, Opus 5 as Fable fallback; degradation mode instead of a fixed Grok assignment when external providers are unavailable; IDs in Cursor format `name[key=value]`.
- `modules/tools.md#llm`, `modules/triage.md` §9 and both prompts reference policy fields (`entry_points.orchestrator_main_thread.default_model_id`, `forbidden_at_entry`, `ladder[]`, `never`, `fallback_when_external_api_exhausted`) instead of model literals.
- `manifest.json`: `config-model-policy.load_trigger` names the consuming scripts; `script-lint-lawbook.purpose` counts 27 checks.

### Fixed
- `modules/tools.md`, `modules/triage.md` and the prompts still named a main-thread default two market changes old; the policy is the only source (`LAW-MODELS`).
- The state schema rejected `entry_point`, which policy and `modules/tools.md#llm` require in `model_usage[]`.

### Unchanged (bewusst)
- Ladder content, never list and rule texts of `config/model-policy.json`; state schema `2.0.0` (additive, precedent: 2.1.0 `write_paths` in the handover schema).

## [2.1.0] — 2026-08-22

### Added
- `dod:program_design` for class `feature` and flags `arch`/`conc`/`data`/`irrev`: one-page plan (file tree, signatures, vertical slices with a check command each) before `N4`.
- `dod:human_plan_review` for `feature` plus an elevated flag (`arch`/`conc`/`sec`/`data`/`irrev`): present the plan and wait (`awaiting_user`). Other classes do not wait.
- `effort.n3a` bonus so research does not immediately hit the class cap.
- Model-policy `user_override`: named model request may lift a `never` entry; platform blocks (Fable retention ack) must be stated, never silently swapped.

### Changed
- `N4` DoD: implement in vertical slices; in-slice retries do not increment `test_fix`.
- Effort is per agent; `effort.answer.max_tool_calls` 10 → 20.
- `caps.read_bytes_per_run_max` 120000 → 250000 (a single real research source already exceeded the old cap).
- Approval (`modules/ops.md#approval`) covers plan review as well as `irrev`.
- Handover templates match `schemas/handover.schema.json`; `scripts/validate-handovers.sh` parses nested YAML (PyYAML required; no silent fallback).
- Gate formula includes Extra-Regeln (`manifest.json#/triage/gate_matrix/extra_rules`).
- Handover schema accepts optional `write_paths`.
- `dod:program_design` is the first act at `N4`, `passed` before production code (not a pre-N4 node).
- README names the 2.1.0 plan/slices/caps (human entry, not only the version stamp).

### Unchanged (bewusst)
- Flag algebra still one Zusatz-Gate per flag (High-Water-Mark). SKIP ≠ PASS. Isolation, VCS bans, Quality anti-bloat.

## [2.0.1] — 2026-08-15

### Changed
- README opens with an English lead (what / why / five commands / `AGENTS.md`). German text stays below.
- `lawbook-ci` must be green: no “intentionally red / WP-2..WP-6 open” framing; no `continue-on-error` on proof steps. SKIP / exit 2 still fails the job. `--allow-skip` remains forbidden in CI.
- Linter recognizes explicit `{#anchor}` IDs; manifest entries for v2 modules/config/prompts are schema-complete; `LAW-CLARIFY`…`LAW-OPS` have `rule` + `normative_in`; policy schema covers `clarification`/`ops`. Empty ADR/review globs and the superseded triage-fixtures path are optional.

### Unchanged (bewusst)
- `LAW-*` texts, modules (except missing anchors / one phase name / one script path), role cards (except `business_analyst` heading `Rückgabeformat`), triage algebra, state schema `2.0.0`, TLA+ model.

## [2.0.0] — 2026-08-06

### Breaking
- Bootstrap-Pflichtlektüre: nur noch `AGENTS.md` (≤200 Zeilen). Alte 5-Datei-Bootstrap-Pflicht entfällt.
- Triage: Tracks `fast`/`standard`/`deep` und `complexity_score` ersetzt durch 6 Klassen
  (`answer`/`chore`/`revert`/`spike`/`incident`/`feature`) + 9 Flags; ein Verfahren.
- Gesetzes-IDs: benannte `LAW-*` statt kollidierender Nummern.
- CFG: eine Knotenzählung (`N0…N7` mit `a/b/c`); erweiterte N8–N12-Nummerierung entfällt.
- State-Schema `2.0.0`; Migration: `scripts/migrate-state.sh`.
- Laufzeit: `runtime/` vollständig ephemer; Handovers unter `runtime/handovers/` mit Index + GC.
- Nachweis-Semantik: SKIP / fehlendes Tool = Exit 2, nie PASS.

### Added
- `modules/*` (on-demand), `roles/*` (Karten), `manifest.json`, `config/policy-defaults.json`.
- Skripte: `scripts/lint-lawbook.sh`, `scripts/context-budget.sh`, `scripts/gc-sweep.sh`, `scripts/branch-hygiene.sh`,
  `scripts/check-triage.sh`, `scripts/validate-handovers.sh`, `scripts/state-lock.sh`, `scripts/snapshot.sh`, CI-Workflow.
- `docs/migration-v1-to-v2.md`, MIT `LICENSE`.
- **`LAW-CLARIFY`** + `modules/clarification.md`: Pflicht-Rückfragen bei blockierender Unsicherheit; Anti-Pseudo-Fragen; Phase `awaiting_user`.
- **`LAW-MODELS`** + `config/model-policy.json`
- **`LAW-QUALITY`** + `modules/quality.md`: Regression by Design, Test-Disziplin (kein Suite-Bloat)
- **`LAW-ASSIGN`/`LAW-OPS`** + `modules/ops.md`: Assignment-Ledger mit task_id (UUID), Resume, irrev-Approval, Kosten, Audit-Log: konfigurierbare LLM-Leiter und Never-Liste (kein Hardcode in AGENTS.md).
- Main-Thread Context-Clean-Abschnitt in `AGENTS.md`.

### Changed
- Alte Top-Level-Normdateien sind Kompatibilitäts-Stubs (≤10 Zeilen) mit Verweis.
- Bootstrap-Prompt und README auf v2 umgestellt.
- Knoten in `modules/workflow.md` mit Klartext-Namen (Eingang/Start/Einordnung/…).
- `templates/handover-filled-example.md` und [`templates/skill-template/SKILL.md`](templates/skill-template/SKILL.md) auf v2-Sprache/`task_id` gezogen.
- UI-Qualität (`modules/quality.md#ui`): Playwright-/E2E schmal bei Flag `ui`; bildbasiertes Agent-Review bei komplexer UI; Verifikations-Screenshots nur ephemer (`proof-artifacts/` / `runtime/tmp/`), nie committen.
- Architektur-Kern in `modules/quality.md#by-design`: SOLID-Kurzabsatz (SoC/SRP/ISP/DIP, keine Zyklen; optionale Cycle-Tools nur im Zielprojekt).
- **Model-Policy v1.1:** Main-Thread/Orchestrator (`N0`–`N2`, `N7`) startet verpflichtend mit `grok-4.5-high` (`entry_points.orchestrator_main_thread`); Composer bleibt Standard für Coding-Sub-Agenten. Begründung: Triage-Algebra ist deterministisch, Erst-Klassifikation nicht (A-12).
- **Stall-Watchdog** (`modules/ops.md#stall`): `last_progress_at`; Stall nach `assignment_stall_minutes` (15); Hard-Timeout 90; max. 1 Retry — Main-Thread wartet nicht endlos auf hängende Sub-Agenten.
- **Mini-Tasks:** nach Pflicht-Triage leichte Klassen `answer`/`chore` (nicht vorschnell `feature`); Effort-Caps bleiben führend.

### Removed
- Root-State-Datei (`<.agent-state.json>`) (verbotener Legacy-Pfad; Beispiel nur noch unter `examples/`).
- `<workflows/triage-decision-matrix.md>` (ersetzt durch `modules/triage.md`).
- `<proofs/termination-proof.md>` (ersetzt durch `modules/workflow.md` (Rank-Funktion) + `specs/coverage.md`).
- `<templates/handover-example.md>` (veraltetes Doppelbeispiel).

## [1.3.1] — 2026-07-06

### Added
- **`cycles.one_shot_escalations`** in `schemas/agent-state.schema.json`: maschinenlesbare
  Boolean-Flags für die One-shot-Rückkanäle **N5 → N3b** (`requirements_gap_n5_n3b`)
  und **N5 → N3c** (`architecture_drift_n5_n3c`), die in v1.3.0 als Gesetz definiert,
  aber nicht schema-seitig erzwungen waren.
- **`cycles.loop_history`** erweitert: `loop`-Enum um `requirements_escalation` und
  `architecture_escalation`; optionale Felder `from_node`/`to_node` für Audit-Trail.

### Changed
- `workflow-cfg.md` §5.3 (One-shot-Eskalations-Tracking), §8 Orchestrator-Pflichten;
  `AGENTS.md` Gesetz-2-Zykluslimit und Gesetz-4-Zustandsfeld-Tabelle;
  `<proofs/termination-proof.md>` §7 (Laufzeit-Enforcement-Hinweis).
- Versions-Bump aller Kerndokumente auf **1.3.1** (`AGENTS.md`, `README.md`,
  `workflow-cfg.md`, `memory-policy.md`, `skills-policy.md`, `tools-registry.md`,
  `handover-template.md`, `<workflows/triage-decision-matrix.md>`,
  `<proofs/termination-proof.md>`).
- `schemas/agent-state.schema.json` (`schema_version` const) und alle Instanzen/Beispiele
  (`<.agent-state.json>`, `handover-template.md`, `templates/handover-filled-example.md`) auf
  `1.3.1` gehoben.

### Unchanged (bewusst)
- **`specs/workflow.tla` / `specs/workflow.cfg` nicht geändert:** One-shot-Eskalationen
  bleiben im TLA+-Modell als knoten-lokale, endliche Aktionen abstrahiert; die neuen
  Schema-Flags sind Laufzeit-Enforcement für Orchestrator/Engine, keine Topologieänderung
  (`<proofs/termination-proof.md>` §7).

## [1.3.0] — 2026-07-06

### Added
- **Architektur-Konformitäts-Gate (Drift-Prävention ohne Bloat):** Schließt die
  Lücke, dass **Architektur-Drift** auf normalen Features (Standard-Track) bisher
  unadressiert war, weil der Architect ausschließlich Deep-Track-exklusiv ist.
  Neues, leichtgewichtiges **Architektur-Konformitäts-Gate** als Pflicht-DoD des
  **Tester & Reviewer** (N5) im **Standard- und Deep-Track**: wächterhafte
  Drift-Erkennung (Modulgrenzen, Abhängigkeitsrichtung, Schichtung, Muster) —
  **keine** Architektur-Autorschaft.
- **Begrenzter Eskalations-Rückkanal N5 → N3c (max 1×):** Stellt das Gate
  **echten** Architekturbedarf fest (neue Komponente/Abhängigkeitsrichtung/
  Querschnittsbelang), wird auf Deep-Track hochgestuft und der Architect
  nachträglich gespawnt — statt Drift still durchzuwinken. Symmetrisch zum
  bestehenden N5 → N3b (Anforderungslücke, max 1×).

### Changed
- **Prinzip „Architektur-Autorschaft vs. Architektur-Konformität"** eingeführt:
  Autorschaft (Entwurf/ADR/TLA+) bleibt Deep-Track-exklusiv (Anti-Overengineering);
  Konformität (Drift-Check) gilt auf Standard + Deep. Verankert in `AGENTS.md`
  (§2.5, §3.3, §3.5, §6-DoD-Tabelle N8), `workflow-cfg.md` (§1 ASCII, §2 N5-DoD,
  §3.1–3.3 Track-Pfade, §4, §5.1 Rückkanal-Tabelle, §6.3 Terminierung) und
  `<workflows/triage-decision-matrix.md>` (Rollen-Ketten, Anti-Overengineering-Regel 4).
- Versions-Bump aller Kerndokumente auf **1.3.0** (`AGENTS.md`, `README.md`,
  `workflow-cfg.md`, `memory-policy.md`, `skills-policy.md`, `tools-registry.md`,
  `handover-template.md`, `<workflows/triage-decision-matrix.md>`,
  `<proofs/termination-proof.md>`).
- `schemas/agent-state.schema.json` (`schema_version` const) und alle Instanzen/Beispiele
  (`<.agent-state.json>`, `handover-template.md`, `templates/handover-filled-example.md`) auf
  `1.3.0` gehoben. **Keine strukturelle Schemaänderung** — nur Versionskennung.

### Unchanged (bewusst)
- **`specs/workflow.tla` / `specs/workflow.cfg` nicht geändert:** Der neue
  Rückkanal N5 → N3c ist **one-shot** (max 1×) und wird — wie das bereits
  bestehende N5 → N3b — im formalen Modell als knoten-lokale, endliche Aktion
  abstrahiert. Die geprüften Invarianten (`InvCycle` `cycle ≤ 3`, `InvDepth`
  `depth ≤ 4`, `InvTerminal`) und der Terminierungs-/Deadlock-Beweis bleiben
  unverändert gültig (Begründung: `workflow-cfg.md` §6.3, `<proofs/termination-proof.md>` §7).
  Die CFG-Topologie ändert sich damit **nicht materiell**.

## [1.2.0] — 2026-07-06

### Added
- **`skills-policy.md`** — verbindliche Governance für **Agent Skills** (SKILL.md-Datei):
  schließt die Lücke, dass „Skills" als prozedurales Gedächtnis bisher referenziert,
  aber nicht definiert war. Enthält SOTA-Grounding (offener Agent-Skills-Standard,
  Progressive Disclosure), CoALA-Einordnung (Gesetz 9), Entscheidungsmatrix
  (Skill vs. Rule vs. `AGENTS.md` vs. MCP), Orte/Scoping (kein Cross-Project-Leakage),
  DoD/ausführbare Nachweise und die begründete Entscheidung, **keine** projektspezifischen
  Skills im Gesetzbuch auszuliefern.
- **`templates/skill-template/SKILL.md`** — spec-konforme, paste-ready Vorlage zum Kopieren
  ins Zielprojekt (`.cursor/skills/<name>/`), analog zu `handover-template.md`.
- **`CHANGELOG.md`** — diese Datei (schließt die Governance-Lücke „versionierte Revisionen
  gefordert, aber keine Änderungshistorie geführt").

### Changed
- Versions-Bump aller Kerndokumente auf **1.2.0** (`AGENTS.md`, `README.md`,
  `workflow-cfg.md`, `memory-policy.md`, `tools-registry.md`, `handover-template.md`,
  `<workflows/triage-decision-matrix.md>`, `<proofs/termination-proof.md>`).
- Querverweise auf `skills-policy.md` ergänzt in `AGENTS.md` (§3.14, §9 Quellen),
  `README.md` (Struktur + Skills-Abschnitt), `memory-policy.md` (§1, §7, §8-Cursor-Tabelle)
  und `tools-registry.md` (§3.9).
- `schemas/agent-state.schema.json` (`schema_version` const) und alle Instanzen/Beispiele
  (`<.agent-state.json>`, `handover-template.md`, `templates/handover-filled-example.md`) auf
  `1.2.0` gehoben. **Keine strukturelle Schemaänderung** — nur Versionskennung.

## [1.1.0] — 2026-07-06

### Added
- **`memory-policy.md`** — **Gesetz 9** (Memory/Gedächtnis) als erstklassiges Gesetz:
  CoALA-Taxonomie (working/episodic/semantic/procedural), Scoping, TTL/Bi-Temporalität,
  Provenienz, ASI06-Poisoning-Abwehr, Cursor-Integration.
- `memory`-Objekt im State-Schema; Memory-Gates an N1 (Ingestion) und N7 (Consolidation);
  Memory Curator-Rolle (`AGENTS.md` §3.14); Handover §7a (Gedächtnis-Übergabe).
- Konsum-/Vendor-Muster für Zielprojekte (Drei-Ebenen-Trennung) in `AGENTS.md` §0 / `README.md`.
- Ausführbare Beweise: `scripts/verify-proofs.sh` (ajv, gitleaks, TLC); konsolidierte
  TLA+-Konfiguration `specs/workflow.cfg`.

## [1.0.0] — Basis

### Added
- Verfassung `AGENTS.md` (9 Gesetze), `workflow-cfg.md` (CFG + Terminierungs-/Deadlock-Beweis),
  `tools-registry.md`, `handover-template.md`, JSON-Schema, TLA+-Spezifikation, Templates.

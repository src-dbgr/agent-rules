# agent-rules

Rules for AI coding agents. Two generations live in this repository:

- **v2 (normative, current 2.1.2, model policy 1.8.0):** an executable rule book for multi-agent
  software work. One core file (`AGENTS.md`) is mandatory; modules and role cards load on demand
  under a counted context budget. A gate passes only with an executed proof; SKIP (exit 2) is
  never PASS. The v2 rule text (`AGENTS.md`, `modules/`, `roles/`) is written in German.
- **v3 (preview, not yet normative):** a single agent by default, one short core with defined end
  states, enforcement through git and Claude Code hooks instead of prose, skills on demand, and
  evals that must show v3 is at least as good as v2 before it replaces it. Everything in v3 is
  English. See `v3/` and `docs/v3/DESIGN.md`.

```bash
git clone https://github.com/src-dbgr/agent-rules.git
bash scripts/lint-lawbook.sh --all --strict
bash scripts/context-budget.sh --reading-list --class chore --node N2 --role developer
bash scripts/check-triage.sh
bash scripts/verify-proofs.sh
```

## v2 — rule book

> **Version:** 2.1.2  
> **Status:** binding (normative)

A constitution for multi-agent work: hierarchy, triage, delegation, definition of done with
executable proofs. **v2** is a context diet compared with v1.3.x.

### What v2 changed

| Problem in v1 | Solution in v2 |
|---------------|----------------|
| Bootstrap ~2,000 lines per agent | Only `AGENTS.md` ≤ 200 lines; the rest on demand |
| 3 tracks, two scorings | 6 classes + 9 flags, one procedure |
| Handover and runtime clutter | Retention + GC (`scripts/gc-sweep.sh`) |
| Branches pile up | Report + dry run (`scripts/branch-hygiene.sh`) |
| SKIP counted as PASS | Exit 2 = not proven |

### What 2.1.0 added

| 2.0.1 | 2.1.0 |
|-------|-------|
| Production code could start at once | One-page plan first; no production code without a passed plan |
| No stop at the plan | Stop only for features plus security, architecture, concurrency, data or irreversibility |
| Implementation as one block | Vertical slices; one executed check command per slice |
| 10 tool calls, 120,000 bytes read | 20 calls per agent, 250,000 bytes, extra research allowance |

### Quick start

1. Read **`AGENTS.md`** (the only mandatory reading).
2. Triage: set class + flags.
3. Reading list: `bash scripts/context-budget.sh --reading-list --class <k> --node <n> --role <r>`
4. Delegate with `templates/handover.md`.
5. Check: `bash scripts/lint-lawbook.sh --all --strict`

Migration from v1: [`docs/migration-v1-to-v2.md`](docs/migration-v1-to-v2.md).  
Copy-paste prompt: [`prompts/project-bootstrap-prompt.md`](prompts/project-bootstrap-prompt.md).

### Use in a target project

```bash
git clone https://github.com/src-dbgr/agent-rules.git .agent-rules
```

Add `runtime/` and `.agent-rules/` to `.gitignore`. Runtime data is ephemeral.

### Laws (short)

20 named IDs (`LAW-HIERARCHY` … `LAW-OPS`) — table in `AGENTS.md`.
Details only in the referenced modules (single source of truth).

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

## Structure

```
AGENTS.md                 # v2 core (mandatory)
modules/                  # v2, on demand (workflow, triage, context, lifecycle, …)
roles/                    # v2, one card per role
config/policy-defaults.json
manifest.json             # v2 structure single source of truth + reading lists
schemas/                  # state, handover, manifest, policy
scripts/                  # lint, triage, gc, budget, branch hygiene, …
templates/handover.md
docs/migration-v1-to-v2.md
docs/v3/                  # v3 preview: design, consistency check (not normative)
v3/                       # v3 preview: core, hooks, skills, installer, tests, evals
```

Old top-level files (`workflow-cfg.md`, …) are **stubs** with a pointer.

## License

MIT — see `LICENSE`. Changes to the v2 rule book need a version bump and a `CHANGELOG.md` entry.

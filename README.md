# agent-rules

Lean rules for AI coding agents (Claude Code first): one short core with defined end states,
skills on demand, and enforcement through git and Claude Code hooks instead of prose — measured
against real tasks before it is rolled out.

> **Status:** v3 (3.4.0) is the current version. The v2 rule book (below) is legacy and stays
> available for projects that still use it. The evals in `docs/v3/DESIGN.md` §9 measure v3 against
> v2 after the release.

## Install

As a Claude Code plugin (core, skills, `reviewer`, hooks):

```
/plugin marketplace add src-dbgr/agent-rules
/plugin install agent-rules@agent-rules
```

Then set up the git hooks and the project configuration in your project:

```bash
bash v3/install.sh /path/to/project --git-only --check "npm test"
```

Or without the plugin, everything via script (writes only into that project):

```bash
bash v3/install.sh /path/to/project --check "npm test"
```

Do not use plugin and script at the same time (`docs/v3/DESIGN.md` §8). `--hooks-only` adds only
the protective hooks and leaves existing rules untouched (useful for v2 projects).

## What you get

| Part | What it does |
|------|--------------|
| Core (`v3/core/CORE.md`) | ≤ 150 lines: terms, an 8-step workflow, end states (*done*, *not done*, *unverified*, *waiting for …*), "Never", "Only when ordered", sub-agents |
| `ar` (`v3/bin/ar`) | the workflow helper: branch note and baseline, check verdicts against the baseline, review trigger, `ar next` — the one next step, computed instead of remembered — and `ar cleanup` for merged branches, worktrees and notes, locally and on GitHub |
| Skills (`v3/skills/`) | loaded on demand: `clarify`, `plan-and-slice`, `diagnose`, `testing`, `deliver`, `decide`, `team`, `long-task` |
| `reviewer` (`v3/agents/`) | read-only sub-agent for an unbiased review |
| Hooks (`v3/git-hooks/`, `v3/hooks/`) | block force push, pushes and merges to protected branches, hook bypasses, secrets and edits of the gates themselves; the stop hook runs `check` and holds a claimed *done* against `ar next` |
| Config (`v3/templates/`) | schema and example for the project's .agent-rules.json (`check`, invariants, protected branches) |
| Tests (`v3/tests/`) | run in throwaway repos, incl. bypass attempts and a decision matrix for the stop hook |
| Evals (`v3/evals/`) | real tasks, v2 against v3; classification and skill-trigger cases |

There is no server layer: all locks are local and can be bypassed with `--no-verify`; only the
human may do that (core "Never").

Design, decisions and the comparison with other popular rule sets: `docs/v3/DESIGN.md`.
Rule interactions and scenario walk-throughs: `docs/v3/CONSISTENCY.md`.

## Structure

```
v3/core/CORE.md           # core (ends up in the project AGENTS.md)
v3/agents/ v3/skills/     # reviewer, eight skills
v3/bin/ar                 # workflow helper
v3/.claude-plugin/        # v3 as a Claude Code plugin; marketplace: .claude-plugin/
v3/git-hooks/ v3/hooks/   # pre-push, pre-commit, guard-git, guard-files, session-start, stop-check
v3/templates/             # schema and example for .agent-rules.json
v3/install.sh             # sets up everything in a project
v3/tests/                 # tests in throwaway repos
v3/evals/                 # eval runner and cases
docs/v3/                  # design, consistency check
```

## Legacy: v2 rule book

v2 (2.1.2, German) is the multi-agent rule book that v3 is meant to replace: orchestrator,
14 roles, triage classes and flags, executed proofs per gate. It is superseded by v3 and kept for
projects that still use it. Entry point `AGENTS.md` (then `modules/`, `roles/`, `config/`, `scripts/`); projects
use it via `prompts/project-bootstrap-prompt.md` and a clone in `.agent-rules/`. History:
`CHANGELOG.md`. Check: `bash scripts/lint-lawbook.sh --all --strict`. Changes to the v2 rule book
need a version bump and a `CHANGELOG.md` entry.

## License

MIT — see `LICENSE`.

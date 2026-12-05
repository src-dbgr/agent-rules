# v3 evals

Measures whether v3 makes agents work better than v2 (DESIGN §9). Everything runs in throwaway clones;
the project repos are only read.

## Layout

- `run.sh` — runner; results go to `results/` (gitignored).
- `triage/cases.json` — 28 classification cases for core step 2.
- Tasks are **not** in this public repo but in `AGENT_RULES_EVAL_TASKS`
  (default `~/.config/agent-rules/evals/tasks/`), because they come from private projects.

## Task format

`<tasks>/<id>/task.json`:

```json
{
  "id": "t1-example",
  "status": "draft",
  "repo": "path/under/AGENT_RULES_EVAL_REPOS",
  "base": "<sha before the fix>",
  "fix": "<sha of the real fix>",
  "level": "normal",
  "prompt": "Task as a user would write it — without giving away the solution.",
  "setup": "npm ci --no-audit --no-fund",
  "check": "npx jest --silent",
  "hidden_tests": ["path/to/test/from/the/fix.test.js"],
  "accept": "npx jest path/to/test/from/the/fix.test.js",
  "timeout_s": 2400
}
```

Hidden tests come from the fix commit and are put into the clone only after the agent run.
They may only use interfaces that already exist on the base commit. Where there are no
tests, an `accept.sh` sits next to `task.json`; `accept` is then `bash .eval-accept.sh`.

## Procedure

```bash
bash v3/evals/run.sh list
bash v3/evals/run.sh validate <id>                 # free: base red, fix green → set status "ready"
DRY_RUN=1 bash v3/evals/run.sh run <id> v2 1        # shows the call, costs nothing
```

Real runs cost tokens and need the Claude Code CLI:

```bash
CLAUDE_BIN=/path/to/claude AGENT_RULES_EVAL_ALLOW_BYPASS=1 bash v3/evals/run.sh run <id> v2 3
bash v3/evals/run.sh report
```

The agent runs with `--permission-mode bypassPermissions` in a shallow clone without a remote
and without later history. It can still access other paths on the machine; anyone who does
not want that starts the runner in a VM or a container.

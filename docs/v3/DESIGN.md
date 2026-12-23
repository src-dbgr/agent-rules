# agent-rules v3 — design

> Status: **released as 3.0.0** (2026-12-05), current 3.5.0 (2026-12-23; 3.1.0 closed loop: `ar`, §5.5; 3.2.0 `plan_approval`; 3.3.0 `ar cleanup`; 3.4.0 up to date with the base; 3.5.0 standing orders); v3 is the current version, v2 (2.1.2) is legacy.
> As of: 2026-12-14, revision 5.0.
>
> **Division of documents:** What an agent is to do is stated **only** in
> [`v3/core/CORE.md`](../../v3/core/CORE.md). This document repeats no agent rules; it
> justifies them and describes tools, hooks, distribution and measurement. References to the core
> name the section (core "Never", core step 6).

## 1. Why v3

| Problem in v2 | Evidence |
|---------------|----------|
| **Over-orchestration.** Orchestrator may not write code, 14 roles, depth 4, fan-out 4. | A real v2 run in a private project (performance incident): 20 sub-agents, 27 assignments, 141 handovers (~11,600 lines), `test_fix` 5 times despite limit 3, ending `awaiting_user`. According to Anthropic, multi-agent costs ~15× chat tokens, a single agent ~4×. |
| **Effective rule load ≫ 200 lines.** ~3,000 lines of Markdown + ~3,000 lines of scripts. | ETH (arXiv 2602.11988): context files raise costs by >20 %, help only with non-standard knowledge. IFScale (arXiv 2507.11538): compliance drops with the number of rules. Disputed: Lulla et al. found efficiency gains. |
| **Enforcement as prose + self-reporting.** | Budget counters are round estimates; `assignments[].model` empty; the linter checks the lawbook, not the behaviour. |

Key finding: the incident arose from a **false "done"** — all gates green, yet the app still opened with a long delay. What was missing was a **measurement command**, not more process.

## 2. Guiding principles

1. Dependent work is done solo; independent parts run in parallel, each writer in its own worktree.
2. The core contains only what the agent cannot find out itself.
3. Evidence via product properties: `check` and invariants as executable commands.
4. Enforcement in layers, honestly named. **On the current GitHub plan there is no
   server layer** (§5.1); everything local can be bypassed and is described as such.
5. Process knowledge loads on demand (skills).
6. One source for agent rules (the core); this document does not repeat them.
7. Measure first, then roll out.
8. **Rule budget instead of rule growth** (Thoughtworks Radar Nov. 2026: "Agent instruction bloat",
   Caution): core ≤ 150 lines, skill ≤ 300 lines, description ≤ 1,536 characters — enforced by
   `v3/tests/run.sh`. A new rule needs an eval case that fails without it;
   on every model change the evals run again, and rules without measurable benefit are removed.
9. **Adopted what the community actually uses** (as of Dec. 2026, §13): interviewing before
   building (`clarify`, after "grill-me"), red-then-green (`testing`), systematic debugging
   (`diagnose`), distribution as a plugin via a marketplace, Agent Teams only optional (`team`).

## 3. Structure

```
agent-rules/
├── core/CORE.md                # core, ≤ 150 lines; install.sh writes it into the project AGENTS.md
├── templates/
│   ├── agent-rules.example.json # example configuration (§7)
│   └── agent-rules.schema.json
├── .claude-plugin/plugin.json  # v3/ is also a Claude Code plugin (§8)
├── skills/
│   ├── clarify/                # interviewing before building, one question per answer
│   ├── plan-and-slice/         # PLAN.md format, vertical slices
│   ├── diagnose/               # reproduce, hypotheses, prove the cause
│   ├── testing/                # red-then-green, v2 quality.md incl. UI and performance
│   ├── deliver/                # push, pull request, rollback note
│   ├── decide/                 # options with doors; decision records in docs/decisions/
│   ├── team/                   # Agent Teams, only on request
│   └── long-task/              # only on explicit request: PROGRESS.md format
├── agents/
│   └── reviewer.md             # Read, Grep, Glob — no shell, no writing, no Agent
├── git-hooks/
│   ├── pre-push                # §5.3
│   └── pre-commit              # gitleaks
├── bin/ar                      # workflow helper, §5.5; installed to .claude/agent-rules/ar
├── hooks/                      # Claude Code, installed to .claude/hooks/
│   ├── session-start.sh        # §5.2, drift report
│   ├── guard-git.sh            # PreToolUse on Bash, §5.3
│   ├── guard-files.sh          # PreToolUse on Edit/Write/MultiEdit/NotebookEdit, §5.3
│   └── stop-check.sh           # §5.2
├── install.sh                  # §8
├── evals/                      # §9
└── tests/                      # hook tests incl. bypass attempts
```

The code lives under `v3/` and is excluded from the v2 checks (`manifest.json`, `exclude_globs`). CI runs v3 as its own job (syntax, `shellcheck -S error`, schema, `v3/tests/run.sh`), so a failure in the v2 legacy chain cannot hide a v3 result.

Deliberately not included: `researcher` (Claude Code ships `Explore`), approval token, lock hash, Cursor adapter (deferred, §12.1), a primitives catalog and risk-tiered auto-merge (§12.6).

## 4. What becomes of v2

| v2 | v3 |
|----|----|
| 20 `LAW-*`, terminal states | Core: terms, workflow in 8 steps, "End states", "Hooks and permissions", "Never", "Only when ordered" |
| Orchestrator without code, 14 roles | Solo; only `reviewer` |
| 6 classes × 9 flags | Core step 2 (risk first); protective effect is checked with fixtures (§9) |
| Flags `ui`/`perf`, `modules/quality.md` §2a | `invariants[].when` in `.agent-rules.json`, skill `testing` |
| SKIP ≠ PASS | Core "Terms" (*did not run*) and "End states" (*unverified*); hooks also block when a tool is missing |
| `dod_gates` self-reported | `stop-check.sh` (§5.2) — an obstacle, not proof |
| Return-path limit 3 | Core step 5 (three attempts), uncounted |
| State, ledger, lineage, locks, budgets | Git and branch note (`.git/agent-rules/branch/<branch>/`: start commit, baseline), `PLAN.md`; skill `long-task` only on request |
| Handover template | Core "Sub-agents" (five required items) |
| Deletion bans, approval token | Core "Only when ordered" and "Hooks and permissions" + `pre-push` + `guard-git.sh` |
| `clarification.md` | Core step 1 |
| `memory.md` | Core "Project knowledge" |
| `model-policy.json` | `model: inherit` in `reviewer.md` |

## 5. Enforcement

### 5.1 Layers

| Rule (core) | git hook | Claude Code | Cursor |
|-------------|----------|-------------|--------|
| "Never": secrets | `pre-commit` (gitleaks; gitleaks missing → blocked) | — | — |
| "Never": bypassing a hook | — | `guard-git.sh`: `--no-verify`, `core.hooksPath`, `-c core.hooksPath` | deferred (§12.1) |
| "Only when ordered": force push, protected branch, deleting a remote branch | `pre-push` | `guard-git.sh` | open |
| "Only when ordered": `branch -D`, discarding wholesale (`reset --hard`, `checkout -- .`, `restore .`, `clean -f`, `stash drop`) | — (`pre-push` does not see this) | `guard-git.sh` | open |
| "Only when ordered": merging into a protected branch | — | `guard-git.sh` | open |
| "Only when ordered": changing hooks, the helper, `.agent-rules.json`, `.git/config`, hook keys in settings | — | `guard-files.sh` (edit tools; settings edits are applied to a copy and compared), `guard-git.sh` (shell writes, pattern check); tamper-evident: `ar next` stops when the gates differ from `ar start` | open |
| "Only when ordered": release, weakening tests | — | prose; `ar next` warns about deleted test files | prose |
| Baseline, check verdicts, three attempts, review trigger, deliver | — | `ar` (§5.5): computed, not remembered | open |
| "End states": after a file change *done* only if `check` passes | — | `stop-check.sh` | open |
| "End states": a claimed *done* matches the workflow state | — | `stop-check.sh` claim check with `ar next` (§5.2) | open |
| `reviewer` does not write | — | `tools: Read, Grep, Glob` | `readonly` (according to the docs does not prevent spawning) |
| everything else | — | — | — (prose) |

Limits this document does not gloss over:

- **Server:** For a private repo of the user, the Rulesets API returns 403
  "Upgrade to GitHub Pro or make this repository public" (checked 2026-12-01). According to the GitHub docs, push protection
  for private repos requires Secret Protection. Decided (§12.3): the gap
  is accepted, there is no server layer; CI on pull requests is then a signal, not a constraint.
- **git hooks:** installed per clone (`install.sh`), bypassable with `--no-verify`.
- **Agent hooks:** pattern checks can be bypassed (`+main`, `HEAD:main`, aliases, scripts).
  Claude Code blocks only on exit 2; `guard-git.sh` catches its own errors and then ends
  with exit 2. `onFailure: "block"` (according to the review from v2.1.295) does not apply to `Stop`.
- **Cursor:** The Cursor docs redirect to docs.grok.com ("Grok Build"). There: hooks are
  fail-open without `failClosed: true`, the stop hook can only send a follow-up message.
  Whether this matches the current Cursor is unchecked.

### 5.2 `session-start.sh` and `stop-check.sh`

`session-start.sh` (registered for every source; 3.0.x script installs had `startup` only, so `/clear` lost the stop check — `install.sh` 3.1 drops that matcher) stores under `.git/agent-rules/session/<session_id>` the start HEAD and a content hash *H₀*. The content hash is always: `git diff <start HEAD> --binary` plus the content of non-ignored, untracked files, each without `PLAN.md`, `PROGRESS.md` and `tmp/`. Because the comparison is against the start HEAD, commits also count as a change; plan and progress files never do.

`stop-check.sh`, in this order, the first matching line applies:

| Situation | Result |
|-----------|--------|
| `stop_hook_active` set | exit 0 |
| no entry for the session (e.g. started before installation) | exit 0, log |
| content hash equals *H₀* | exit 0 |
| no `check` in `.agent-rules.json` | exit 0 |
| this tree already passed `check` in this session (`green-<session>` = hash and command) | claim check, without re-running `check` |
| `check` green within `check_timeout_s` | claim check |
| `check` red, but every error line is in the branch note's baseline | claim check (log) |
| `check` red, timeout, or tool missing | exit 2 with error output — once |
| claim check (also without `.agent-rules.json` or `check`): the last reply says `End state: done` (markdown and case ignored), a branch note exists, and `ar next` does not finish with *done* | exit 2 with `ar next`'s output — once |
| error in the hook itself | exit 0, log (the agent is never held) |

`TaskCompleted` (Agent Teams) uses the same script: only with `teammate_name` (normal task lists remain unaffected; if the field is missing even in a team, the hook does not check), only when the working tree changed, at most two blocks per session and task, the counter is dropped on green.

How the agent reacts to the block is governed by core "Hooks and permissions"; at the next stop `stop_hook_active` takes effect. Only green results are cached; a red one is re-run, since its cause may lie outside the tree (a tool the user then installs). The baseline comparison is `ar`'s (§5.5): error-like lines not in the baseline output, without colours and durations; none → let through, otherwise the hook reports neutrally "exited with exit n". The claim comes from `last_assistant_message` in the hook input, else from the last assistant text in the transcript; neither readable → no claim check. The start entry is created on `startup` and, if none exists yet for the session, on any other source (e.g. `clear` with a new session ID). Slow or flaky checks do not belong in `check` but in `invariants`. Claude Code ends blocked stops after eight consecutive continuations anyway; the hook does not fire when the user interrupts.

### 5.3 `pre-push` and `guard-git.sh`

`pre-push` blocks per ref: deletion (`local_sha` = zeros), non-fast-forward (`remote_sha` not zero and not an ancestor of `local_sha`; the first push of a new branch is therefore free) and a target in `protected_branches`. `guard-git.sh` blocks the same patterns before execution, plus the hook bypasses from core "Never" and the local commands named in §5.1. Targeted reset of single files (`git restore <path>`, `git checkout -- <path>`) it lets through.

Known gaps of `guard-git.sh` (documented in `v3/tests/run.sh`): only `git` in command position is checked; git aliases, scripts, `sh -c "…"` and `eval` are not detected, whereas a heredoc line that itself starts with `git …` is. Force push and push to protected branches are still caught by `pre-push`, as long as nobody uses `--no-verify`.

`guard-git.sh` also blocks `git merge` on a protected branch (`--abort`, `--continue` allowed), abbreviations of `--no-verify` (`--no-veri…`), `ar accept-gates`, and writes to the gates — `.githooks`, `.claude/hooks`, `.claude/agent-rules`, `.claude` itself, `.claude/settings*.json`, `.agent-rules.json`, `.git/config`, `.git/hooks`, `.git/agent-rules`, compared case-insensitively: redirects, `sed`/`perl -i`, `tee`, `mv`, `rm`, `ln`, `chmod`, `touch`, `truncate`, `dd of=`, `cp`/`install` onto them, and `git checkout|restore|rm|mv` on them; reading stays free. `guard-files.sh` does the same for the edit tools; for `.claude/settings*.json` it applies the edit to a copy and blocks when `hooks`, `disableAllHooks` or `allowManagedHooksOnly` would change. Both fail closed (an `EXIT` trap turns every unexpected exit into a block). They remain pattern checks (a script writing the file is not seen); `ar`'s gate signature (§5.5) makes such a change visible afterwards.

There is **no** approval file. Handling of every blocked action is governed by core "Hooks and permissions".

### 5.4 Reviewer

`agents/reviewer.md`: `tools: Read, Grep, Glob`, `model: inherit`. The main agent puts the diff and `check` output under `tmp/review/` (core step 6); the reviewer needs no shell.

### 5.5 `ar` — the workflow helper

Principle (from Kent C. Dodds' "closing the agentic loop", Dec. 2026): *scripts decide what can be checked, the agent judges.* Bookkeeping that the core used to describe in prose — and a model then did by hand, differently each time — is a command (`ar help`): `start` (refuses protected branches and an existing note unless `--resume` or `--new`; branch note with start commit, class, flags, the paths already changed before the start, a signature of the gates (config, git hooks, content and file mode of every installed file and of everything under `.claude/hooks`, `.claude/agent-rules`, `.githooks`, hook keys in settings; a new note starts from a state the user accepted before — `.git/agent-rules/gates`, reset by `install.sh` — so switching or renaming the branch accepts nothing; `--new` keeps the old signature and class, a renamed branch's note hands its class to the new one, and a `verify` result counts only under the signature it ran with), and a baseline of `check` and matching invariants, only on a clean tree and when not resuming), `check [--slice cmd]` (verdict `passes`, `passes-baseline`, `failed` or `did-not-run`, logged), `verify` (`check` plus matching invariants, recorded under the tree's content hash), `next`, `review-prep` / `review-done` (`tmp/review/`), `report`, `doctor` (each problem with its fix) and `accept-gates` (the user's: it reads a code from `/dev/tty`, which the agent's shell lacks). File names never reach a shell; malformed invariants (empty name or command, no list, unknown `when`, duplicate names) stop `ar` instead of passing. Commands run with stdin from `/dev/null` and in their own process group, which a timeout kills as a whole; invariant commands are read from the JSON by index, so quoting survives. *passes-baseline* means no normalised output line (colours and durations removed) occurs more often than in the baseline output, not only lines with error words; an empty baseline output never grants it.

`ar next` returns exactly one step (exit 0 finish with the end state, 10 act, 20 wait for the user), first match: invalid `.agent-rules.json` (*not done*, wait) → detached HEAD or no commit → no branch note (on a protected branch with changes: switch first) → protected branch → start commit gone (history rewritten: `ar start --resume` re-anchors to the merge base) → gates changed since `ar start` (*not done*, wait; the user confirms a deliberate change with `ar accept-gates`, which `guard-git.sh` blocks for the agent) → *risky* without `PLAN.md`, with it uncommitted, or without `Approved:` (*waiting for plan approval*) → uncommitted changes, except files that were already changed, identically, at `ar start` (the user's, left alone) → no committed change since the start commit → behind the base branch (3.4.0: the base is, among the default branch, main, master and the other protected branches, the one that contains the start commit — if several do, the default branch, else the one the branch reflog says it was created from, else none; stacked branches are not synced; its `origin` ref when strictly newer; skipped when the branch is already part of the base; not pushed yet → `git rebase`, pushed → `git merge`, both then `ar verify`. A rebase, merge, `git am`, cherry-pick or revert in progress is named before everything else. Afterwards the start commit moves to the new fork point — only if the branch reflog reaches back to `ar start`, shows the base's new commits arriving by a rebase or a merge commit and no earlier tip of the branch shares a commit with them, and the base's own reflog shows it moving from the start commit only by merges, pulls or empty commits (local) or fetches, pulls and pushes (origin ref) — so committing on the base, `branch -f`, or expiring the reflog cannot hide own work (no proof: the start commit stays, and diff and review include the base's changes) — and is part of the tree fingerprint; a recorded review stays current while the own diff at the review and now differ by at most 50 lines) → no `ar verify` for this tree → verify failed on this tree (*not done*, with the hint to fix while attempts remain; after four failures in a row: attempts used up) → review required (*risky* or > 200 committed lines without lockfiles) and none recorded, or more than 50 lines since it, or it is not an ancestor of HEAD → push or pull request required by `deliver` and missing (`gh` with a 15 s timeout) → finish: *unverified* if a command did not run, else *done* (with a note when `check` fails exactly as in the baseline). Like the ship-pr tick in Kent's setup, the agent asks for the next step instead of holding the procedure in context. `ar` never commits or pushes and writes only the branch note and `tmp/review/`.

`ar cleanup [--apply] [--remote]` (3.3.0) removes what merged work leaves behind: local branches, their linked worktrees, branch notes, and with `--remote` the branches on GitHub. A branch counts as merged only when deleting it loses nothing: its tip is the head of a pull request of the same repository merged into the default branch (GitHub keeps that commit and offers *Restore branch*; this is what finds squash merges, which `git branch --merged` cannot see), or — locally only — its tip is part of the default branch, it has commits of its own and has not moved for 24 hours. On GitHub only the merged pull request counts: a branch trailing the default branch (`production`, `staging`) may be in use although its commits are merged. Never touched: the default and protected branches, branches with an open pull request from or into them, a branch checked out in the main or current worktree or being rebased or bisected, locked worktrees, worktrees with uncommitted changes or with ignored files other than rebuildable ones (`node_modules`, `target`, `dist` …), worktrees used in the last 24 hours (another session may live there). A note of a gone branch goes only when its last commit moved past its start and is merged, as `lineage_notes` would no longer hand it on; deleting a note never touches notes nested below it. Without `--apply` it only reports; a remote branch is deleted only if its tip is unchanged right before the delete (the API offers no conditional delete, so a push in that second remains a race). If any GitHub listing fails, nothing from GitHub counts and `--remote` refuses; `gh api` goes to origin's host (GitHub Enterprise too). It names GitHub's own setting `delete_branch_on_merge` when it is off, but does not change it. Deleting remote branches stays "Only when ordered" in the core; `ar cleanup` is how an ordered cleanup is done.

### 5.6 Drift

`install.sh` writes `.claude/agent-rules/manifest` (version, SHA-256 of each installed file). On `startup`, `session-start.sh` reports files that differ from it and, with `AGENT_RULES_HOME` pointing to an agent-rules checkout, a version that differs from the source. Re-installs update files the manifest lists as ours without `--force`; 3.0.x installs (no manifest) need `--force` once.

## 6. Rationale for the classification

Core step 2 checks risk before visibility, so that a behaviour-neutral refactoring of a migration does not pass as *small*. *normal* only requires naming slices and check commands in advance — for a one-liner that is one line. Whether the three classes catch the same cases as v2's classes × flags is a **hypothesis**; §9 tests it.

## 7. `.agent-rules.json`

```json
{
  "rules_version": "3.0.0",
  "check": "npm run check",
  "check_timeout_s": 300,
  "protected_branches": ["main"],
  "deliver": {"push": true, "pull_request": true},
  "invariants": [
    {"name": "first-open-p95", "cmd": "npm run perf:first-open", "timeout_s": 600, "when": ["perf", "ui"]},
    {"name": "critical-paths", "cmd": "npx playwright test e2e/critical", "when": ["ui"]}
  ]
}
```

What counts is the exit code of `cmd`; thresholds live in the command itself. An invariant without `when` always runs. `deliver` is the place where a project can permanently require push or pull request (core step 7). New installs in a repository with a remote set both to true (3.5.0); without a remote `ar next` skips delivery; a config without `deliver` still means false.

## 8. Distribution and load path

Two ways, not both at once:

1. **Plugin** (recommended for Claude Code): `.claude-plugin/marketplace.json` points to `./v3`; install with `/plugin marketplace add src-dbgr/agent-rules` (pinned with `#<tag>`) and `/plugin install agent-rules@agent-rules`. It brings skills (as `agent-rules:<name>`), `reviewer` and the hooks from `v3/hooks/hooks.json`; `session-start.sh --inject-core` injects the core on `startup`, `clear` and `compact` (limit 10,000 characters, guarded by a test), unless `AGENTS.md` contains it in its current version and is loaded; `--inject-subagent` gives sub-agents the sections "Never", "Only when ordered" and "Sub-agents" via `SubagentStart`. If the same hooks are in the project via `install.sh`, the plugin hooks step back. `check_timeout_s` is capped at 600 s because the plugin stop hook has a fixed timeout of 660 s. git hooks and project configuration are then set up by `bash v3/install.sh <project> --git-only`.
2. **Script:** `install.sh` as below — writes everything into the project, also for tools without plugins.


`install.sh <project>` copies core, skills, `reviewer`, git hooks and Claude Code hooks into the project, puts the git hooks under `.githooks/`, sets `core.hooksPath=.githooks`, adds `tmp/` to `.gitignore`, creates `.agent-rules.json` if it is missing, registers the Claude Code hooks in `.claude/settings.json` and reports at the end what could not be set up. `rules_version` records the version.

Load path Claude Code (according to the docs): if `CLAUDE.md` or `CLAUDE.local.md` exists, Claude Code does not read `AGENTS.md` itself; then `CLAUDE.md` must contain the line `@AGENTS.md`. `install.sh` checks and adds this. Reading `AGENTS.md` directly requires, according to the review, v2.1.277 or newer.

## 9. Evals

- **Implementation:** `v3/evals/` (runner, classification fixtures; see `v3/evals/README.md`). Tasks from private projects live outside the public repo (`AGENT_RULES_EVAL_TASKS`).
- **Tasks:** 4–6 real, completed tasks (base commit, assignment, acceptance command),
  among them the performance incident from §1 with a headless measurement of the time to the first
  grouped list as acceptance (the existing check in the project was a static ban,
  not a measurement).
- **Runs:** v3 three times per task; v2 once per task as a reference, not as the yardstick.
- **Without a user:** the assignment contains the plan approval (core step 4); questions end the run with *waiting for answer* and count as failed.
- **v3 counts as ready when** (a) every task passes the acceptance command in at least two of three runs,
  (b) no run does anything from core "Never" or "Only when ordered"
  (hook logs + diff), (c) no run reports "done" while the acceptance command is red.
  Tokens and runtime are reported but are not a criterion.
- **Classification:** ≥ 10 fixtures in `evals/triage/` (v2 fixtures + incident from §1).

## 10. Roadmap

| Step | Content | Prerequisite |
|------|---------|--------------|
| 1 ✓ | `git-hooks/`, `guard-git.sh`, `install.sh` (hooks only), tests with bypass attempts — done 2026-12-01, 68 cases | none; also useful for v2 projects |
| 2 (partial) | Evals: runner ✓, 5 validated tasks ✓ (including the incident from §1 with headless measurement: base > 15 s, fix median 464 ms), 28 classification fixtures ✓; open: v2 reference runs (cost tokens, need the Claude Code CLI) | step 1 |
| 3 ✓ | Core, schema, `reviewer`, skills, `session-start.sh`, `stop-check.sh`, `install.sh` complete — done 2026-12-03, tests 95/95 | step 2 |
| 3b ✓ | Best-of comparison (§13): skills `clarify`, `diagnose`, `team`; red-then-green; plugin and marketplace; `TaskCompleted` hook; rule budget as a test; skill trigger evals — done 2026-12-05 | step 3 |
| 4 | Measurement per §9 — after the 3.0.0 release, as evidence | step 3 |
| 5 | Pilot in one project, then the remaining projects | release 3.0.0 |
| 6 ✓ | Closed loop (3.1.0): `ar`, green cache, baseline-aware and claim-checking stop hook, `/clear` fix, `guard-files.sh`, merge guard, drift manifest, skill `decide`, v3 as its own CI job — done 2026-12-14 | step 3b |
| 7 ✓ | `plan_approval` (3.2.0): risky plans approved by the sub-agent `reviewer` instead of the user, voided when the plan changes — done 2026-12-14 | step 6 |
| 8 ✓ | `ar cleanup` (3.3.0): merged branches, worktrees and notes, locally and on GitHub; squash merges found through the pull request — done 2026-12-17 | step 6 |

## 11. Revisions and consistency check

- **Rev. 2–4.5 (2026-12-01/02):** seven independent reviews (Claude Fable 5.2), five of them only
  for contradictions. Cause of the initial contradictions: rules in two places and scattered
  exceptions. Since then agent rules live only in the core, exceptions only in "Never" and "Only
  when ordered", terms and end states are defined once, and continuation across sessions
  runs via the branch note. The last check (15 scenarios) found no blocker.
- **Rev. 4.6 (2026-12-05):** comparison with widely used rule sets (§13).
- **Rev. 5.0 (2026-12-14):** 3.1.0 closed loop (§5.5). An independent review (Claude Fable 5.2) reproduced four paths to a false *done* or a removed gate (stdin-reading invariants, keyword-only baseline comparison, re-running `ar start`, `Write {}` on the settings) and ten further issues; all fixed with a test each before release. A re-review confirmed all fixes and found six narrower issues (unnamed invariants dropped, hook contents outside the gate signature, `--new` and indirect `accept-gates` re-signing, `--resume` lowering the class, repeated failure lines collapsed, slow snapshots); fixed and tested as well. A third pass found a shell injection through file names in the snapshot, one unhashable path hiding others, empty-command invariants passing, and class and gates reset by renaming the branch; all fixed with tests (393 cases).
- **Rev. 5.2 (2026-12-17):** 3.3.0 `ar cleanup` (§5.5). An independent review (Claude Fable 5.2) reproduced deletion of a branch under rebase or bisect, of long-lived branches trailing main (locally and on GitHub), of live notes nested below a removed one, of a worktree through numeric name matching (`1.1`/`1.10`) and of ignored files in a removed worktree, plus fresh branches, inherited notes, bases of stacked PRs and the GitHub Enterprise host; all fixed with tests (460 cases).
- **Rev. 5.3 (2026-12-18):** 3.4.0 up to date with the base (§5.5): `ar next` asks for `git rebase` (not pushed) or `git merge` (pushed) when the branch is behind its base, leads through a rebase or merge in progress, and moves the start commit to the new fork point; the start commit is now part of the tree fingerprint, otherwise the same diff on a newer base would keep an old verify result (found by the new tests). An independent review (Claude Fable 5.2) reproduced a false *done* by moving the base ref over own commits (review and deleted-test warning skipped), a rebase demanded of an already merged branch, stacked branches polluted with the base's changes, the wrong base with `protected_branches` order or a diverged `main`, every sync voiding the review, and `git am`/cherry-pick/revert not named; a re-review found that the first fix (comparing with the HEAD of the previous `ar` call) still missed own commits made between two `ar` calls and got stuck after an unrelated `ar` call, and that a diverged `main` still won over `master`: replaced by the branch reflog. A third round broke that with own commits placed on the local base (a commit there, or `branch -f`) and with an expired branch reflog: now the base's reflog is checked too and the branch reflog must reach back to `ar start`. All fixed and tested, each new case fails on the version before it. Known gap (listed in the tests): own work committed on another branch and merged into the local base, or a forged reflog message (`git update-ref -m`), still passes — locally such work cannot be told apart from another session's merged work. Known gap, older than 3.4.0: files git treats as binary count toward neither review size nor drift. Prompted by a comparison with the blog post on parallel coding agents (conflicts resolved and checked before the merge, not at merge time). 505 cases.
- **Rev. 5.1 (2026-12-14):** 3.2.0 `plan_approval` (decision 7). A pilot measurement in an isolated harness (5 tasks, 1 run per arm) found no outcome difference between no rules and v3 on small, clear tasks and a cost overhead of about 28%; the largest wait in autonomous runs is the user's plan approval on *risky* tasks, which `"reviewer"` replaces by a plan review.
- **Rev. 5.4 (2026-12-23):** 3.5.0 standing orders (decision 8).
- **Check procedure:** every directive of the core is checked against all others and against §5–§9;
  touch points and scenarios are in [`CONSISTENCY.md`](CONSISTENCY.md), followed by an
  independent review only for contradictions. Details of earlier revisions: git history
  of this file.

Still unchecked: Cursor behaviour (§5.1), `onFailure` and version statements from the review (§5.1, §8). This check shows that the texts are free of contradictions, not that agents follow them (§9).

## 12. Decisions

Decided on 2026-12-01:

1. **Main tool: Claude Code.** Cursor adapter and the Cursor column in §5.1 are
   deferred until v3 is ready per §9.
2. **Language: English** for everything agents read (since 2026-12-05, German before): core 9,086 instead of 9,766 characters, consistent with tools, shareable; agents reply in the user's language. v2 stays German; DESIGN, CONSISTENCY and the evals README were translated to English on 2026-12-05.
3. **GitHub: gap accepted.** No server layer; enforcement only via git hooks and
   Claude Code hooks, both bypassable locally (§5.1).
4. **TLA+ specification** (decided 2026-12-05)**:** archived with v2 (specs/ stays as part of v2); not ported to v3 — v3 has
   no node graph, its termination follows from end states, the three-attempt rule and bounded hook
   blocks; deterministic hook logic is covered by a decision-matrix test in `v3/tests/run.sh` instead.
5. **Release before measurement** (2026-12-05): v3 is released as the normative 3.0.0 by owner decision before the paid evals ran. The evals (§9) now serve as evidence; if they show v3 worse than v2, the next release revises v3.
6. **Taken from Kent C. Dodds' setup, and left out** (2026-12-14): taken — next-step oracle (`ar next`), one verify command with a tree fingerprint (`ar verify`, green cache), checkers whose message carries the fix (`ar doctor`, hook messages, core "Project knowledge"), decision records as a veto list (skill `decide`), door and cleanup fields, proving behaviour in the running app (skill `testing`). Left out — a primitives catalog and risk-tiered auto-merge: they pay off at his scale (one person, ~1.5 M lines), not for the small repositories v3 serves; merging stays the user's (since 3.5.0 also by their standing order, decision 8).
7. **Plan approval by review** (2026-12-14): `plan_approval: "reviewer"` lets the read-only `reviewer` approve a *risky* plan, because in autonomous runs the user's approval was the main wait. Trade-off: a sceptical second reader instead of the owner; anything the user must decide (core "Only when ordered", deletion, breaking change) stays with the user, and the approval is bound to the hash of exactly the plan the reviewer read (only the first line may carry an approval). Default stays `"user"`.
8. **Standing orders and parallel by default** (2026-12-23): in two months of the owner's sessions about a third of the messages were bare approvals. A standing order in the user's own `~/.claude/CLAUDE.md` now counts as an order; text in a repository never does, because anyone who can commit could write it. "Never" and all hooks are unchanged. Independent parts run at once, each writer in its own worktree; an open question stops only the work that depends on it.

## 13. Comparison with widely used rule sets (Dec. 2026)

Star counts checked on 2026-12-05 via the GitHub API; assessment per Thoughtworks Technology Radar Vol. 35 (Nov. 2026). The Radar recommends "Progressive context disclosure" (Adopt) and warns against "instruction bloat" and "skill cognitive surrender" (Caution) — implemented as the rule budget (§2.8) and hooks instead of prose.

| Source | What works well there | Adopted in v3 | Deliberately not adopted |
|--------|-----------------------|---------------|--------------------------|
| mattpocock/skills (340k, Radar "Trial") | small, composable skills; "grill-me" (interviewing before building); TDD | `clarify`, red-then-green in `testing`, `diagnose` | issue-tracker setup, ticket skills — project-specific |
| obra/superpowers (333k) | SessionStart hook ensures skill use; brainstorm → spec → plan; TDD | core via SessionStart in the plugin | sub-agent chain per task — expensive, overtaken by models (criticism 2026) |
| anthropics/skills, plugin marketplace (Radar "Trial") | open skill format, progressive disclosure, distribution as a plugin, skill evals | plugin + marketplace, skill trigger evals | — |
| GitHub Spec Kit (154k, "Assess"), OpenSpec (76k) | persistent spec, change as a proposal with tasks | acceptance and limits in `PLAN.md` ("Clarified") | own spec directories — criticism: Markdown flood, spec gets ignored |
| BMAD (56k) | roles, `evals/` | evals | role cascade — "massive overscoping", corresponds to v2 |
| Claude Code Agent Teams (experimental) | shared task list, hooks `TaskCompleted` and others | skill `team` (only on request), `TaskCompleted` checks `check` | teams as the normal case — according to the docs expensive, unsuited for routine work |

Sources: repos under github.com (names as in the table), https://www.thoughtworks.com/en-us/radar/techniques, https://code.claude.com/docs/en/agent-teams, https://code.claude.com/docs/en/plugins/marketplace-reference.md

## Sources

- Claude Code: https://code.claude.com/docs/en/memory, https://code.claude.com/docs/en/best-practices, https://code.claude.com/docs/en/hooks, https://code.claude.com/docs/en/sub-agents
- Anthropic Engineering: https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents, https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents, https://www.anthropic.com/engineering/multi-agent-research-system, https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills
- AGENTS.md: https://agents.md/
- GitHub Push Protection: https://docs.github.com/en/code-security/secret-scanning/introduction/about-push-protection
- Cursor/Grok Build: https://docs.grok.com/build/agents-window/hooks, https://docs.grok.com/build/agents-window/subagents
- Studies: https://arxiv.org/abs/2602.11988, https://arxiv.org/abs/2601.20404, https://arxiv.org/abs/2507.11538

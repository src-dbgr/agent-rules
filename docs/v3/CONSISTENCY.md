# v3 — consistency check (revision 4.6)

Checked: [`v3/core/CORE.md`](../../v3/core/CORE.md) against itself and against [`DESIGN.md`](DESIGN.md)
§5–§9. Part A lists the places where rules touch; part B plays through 14 scenarios.
Both parts are updated with every change to the core.

## A. Touch points

| # | Touch point | Resolution |
|---|-------------|------------|
| 1 | Several end states match | "End states": the first matching line applies. |
| 2 | Tasks without a file change (question, only push/PR) | Step 2 skips 3–6; "End states" line 3 *done*; step 7 remains. |
| 3 | `check` was already red before | "Terms" *passes*: only errors from the baseline. Empty baseline → only exit 0; errors outside the task are then not fixed (step 5, second line) → *not done*, never an unproven *done*. |
| 4 | Baseline ↔ continuation across sessions | Core step 3, two numbered cases: recorded only if you are **not** resuming **and** `git status` is clean; otherwise empty. When resuming, an existing note applies. Because follow-up messages on the same task count as *resuming*, your own earlier changes do not become baseline. |
| 5 | Start commit ↔ continuation, branched-off branches | Stored in the branch note (HEAD at creation). If the note is missing when resuming (another clone), it is created anew: start commit = current HEAD, baseline empty — defined, but the 200-line limit then only counts from here. |
| 6 | Branch note ↔ hooks | Lives under `.git/`, unversioned; writing it triggers no hook and falls under no list in "Only when ordered". |
| 7 | No `check` | Step 5 first line: commit; "End states" *unverified*. |
| 8 | Check command did not run (tool missing, timeout) | "Terms" with timeout values; neither passed nor failed; step 5 commits; "End states" judges the **last** run. |
| 9 | Three attempts ↔ stop hook | Stop hook message is a check result under step 5; after three attempts commit, *not done*; hook blocks at most once (DESIGN §5.2). |
| 10 | Stop hook ↔ run without file change | *File change* excludes `PLAN.md`, `PROGRESS.md`, `tmp/` — like the content hash (DESIGN §5.2). "Hooks and permissions": only mention in the report; "End states" *done* or *waiting for plan approval*. |
| 11 | Stop hook ↔ *waiting for plan approval* | Content hash without `PLAN.md`, `PROGRESS.md`, `tmp/` (DESIGN §5.2); line 2 (*waiting for plan approval*) takes precedence. |
| 12 | Blocked action (commit, push, command) | Counts as not executed, listed under "Open items"; end state per "End states". No mandatory commit holds the run. |
| 13 | Ordered action blocked ↔ "Never" `--no-verify` | Agent names the command, user runs it (also with `--no-verify`). |
| 14 | "Never" "bypassing a hook" ↔ "changing installed hooks" | Never: bypass for **one action**. When ordered: change permanently. Paths match DESIGN §3 and §8. |
| 15 | Secrets | Only in "Never"; fix the cause, never bypass. |
| 16 | "only what the task asks for" ↔ errors outside / "deleting tests" | Errors outside: do not fix (step 5). Delete tests only if the task asks for exactly that (= order). |
| 17 | `deliver` ↔ protected branch, merging | `deliver` allows only pushing the working branch and a PR; configuration loosens nothing. |
| 18 | First push of a new branch ↔ `pre-push` | Zero `remote_sha` is free (DESIGN §5.3). |
| 19 | Wholesale vs. targeted reset | Wholesale when ordered; single own files free; `guard-git.sh` blocks only wholesale. |
| 20 | `branch -D` ↔ `branch -d` | `-d` free; `-D` when ordered; hook blocks only `-D`. |
| 21 | 200-line limit | Against the start commit from the branch note; stable across sessions as long as the note exists (see #5). |
| 22 | Questions ↔ no user reachable | Questions always end the run with *waiting for answer*, interactive or without a user; no special rule needed. |
| 23 | Branch ↔ `PLAN.md` | Branch and branch note in step 3, before any writing. |
| 24 | Review findings | Fix (counts as an attempt) or justified under "Open items"; otherwise *not done*. |
| 25 | `check` fails in step 6 | Step 6 refers to step 5. |
| 26 | Sub-agent ↔ workflow | Only step 5, committing only in its own worktree, only its own check command, *passes* = exit 0; three return states. |
| 27 | Mandatory review ↔ "do dependent or small steps yourself" | Review is named as its own use of sub-agents. |
| 28 | `reviewer` without shell | Changes nothing; the main agent puts the diff and `check` output under `tmp/review/` (core step 6, skill `team`); `tmp/` is gitignored where `install.sh` ran. |
| 29 | Permission rules | Core "Hooks and permissions" applies to hooks and to permission rules set by the user; `install.sh` sets no deny rule itself. |
| 30 | DESIGN describes agent behaviour | No; §4 and §5 refer to core sections (step 5, "Terms", "End states", "Hooks and permissions"). |
| 32 | Task fixes an error that is in the baseline | "Terms" *passes*: this error never counts as baseline. |
| 33 | Plan approval ↔ new session | Approval is *resuming*; step 4 records `Approved: <date>` in `PLAN.md`. |
| 34 | Sub-agent: errors outside the assignment / no check command | *not done* or *unverified* respectively (core "Sub-agents"). |
| 35 | Blocked check command / note not writable | Check command counts as *did not run*; baseline empty, start commit = HEAD at the start of the run (core "Hooks and permissions"). |
| 36 | Commit ↔ others' uncommitted changes | Step 5: commit only your own files. |
| 31 | Core length | 150 lines; budget ≤ 150 (DESIGN §2.8), enforced by `v3/tests/run.sh`. |
| 37 | Skill `clarify` (one question per answer, at most five) ↔ core step 1 (at most three questions per run) | The limit applies per run; `clarify` asks one per run. End state *waiting for answer* names both sources. |
| 38 | `clarify` for *risky* ↔ classification only in step 2 | `clarify` is in step 4, after the classification. |
| 39 | Teammate of an agent team ↔ main-agent rules | Core "Sub-agents" also applies to teammates; the spawn assignment begins with "You are a teammate." (skill `team`). |
| 40 | Skill `team` ↔ setting `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` | The agent does not set it; without it, it continues working without a team. |
| 41 | `TaskCompleted` ↔ normal sessions with a task list, review teammates, three attempts | Hook checks only with `teammate_name` and only when the working tree changed; at most two blocks per session and task. Core "Hooks and permissions": without your own file change only report and finish again. |
| 42 | Plugin injects core ↔ core already in `AGENTS.md` | Only a current version loaded by Claude Code suppresses the injection (#50); with an older version the header line says that the injected core takes precedence. |
| 43 | Plugin and `install.sh` at the same time | DESIGN §8: not both; `install.sh --git-only` goes with the plugin; technically secured by #51. |
| 44 | `diagnose` "no weakened assertion" ↔ "Only when ordered" | Same rule, only repeated in the skill with a reference to the core. |
| 45 | Who commits for sub-agents and teammates ↔ core step 5 "only files from your task" | Several writers each commit in their own worktree and the main agent merges; a single writer in the shared tree does not commit, the main agent does (core step 5, sub-agents, skill `team`). |
| 46 | Teammate: "only the check command from the assignment" ↔ `TaskCompleted` checks `check` | Skill `team` gives writing teammates a check command compatible with `check`; the teammate handles hook messages per core "Hooks and permissions". |
| 47 | Test first ↔ skill `testing` only when verifying | Core step 5: on a behaviour change the test comes first (skill `testing`); step 6 no longer names the skill. |
| 48 | `diagnose` without reproduction ↔ end states | No question; "End states": *not done* ("a bug to fix could not be reproduced") comes before the *done* without a file change, which applies only if the task required no change. |
| 49 | Interview on request (`clarify` without upper limit) ↔ core step 1 | Step 1 names the case explicitly; one question per run, thus within "at most three per run". |
| 50 | Plugin core ↔ outdated version in `AGENTS.md` or `CLAUDE.md` without import | `session-start.sh` then injects the core anyway; only a current, loaded version suppresses it. |
| 51 | Plugin and `install.sh` at the same time | Plugin stop/guard hooks step back if the installed hooks exist and are registered in `.claude/settings.json`; the core injection depends only on #42/#50. |
| 52 | Core size ↔ SessionStart limit of 10,000 characters | A test in `v3/tests/run.sh` checks that the injected core is < 10,000 characters. |
| 53 | `PLAN.md` template ↔ "already contains `Approved:`" | The template does not contain the line; it is added only on approval (skill `plan-and-slice`). |
| 54 | Answer to a question (= resuming) ↔ no working branch yet | Step 1 switches only if the earlier task has a working branch; otherwise step 3 creates one, and case 1 records the baseline because the branch was created in this run. |
| 55 | Questions in step 1 ↔ skill `clarify` | At most three per run, with `clarify` one; `clarify` follows for *risky* in step 4 or on explicit request. |
| 56 | Skill `deliver` ↔ end state only in step 8 | The skill presupposes no end state; what is still open goes into the PR. |
| 57 | `reviewer` without a check command ↔ return *unverified* | *unverified* applies only to change assignments; the reviewer returns *done* or *not done*. |
| 58 | Skills `diagnose`/`testing` ↔ `.agent-rules.json` and tests | Invariants only proposed, test deletions only when ordered (core "Only when ordered"). |
| 59 | Test first ↔ non-testable behaviour | Core step 5 applies to testable behaviour; otherwise the report names the substitute check (skill `testing`). |
| 60 | Stop hook message ↔ *passes* against the baseline | Since 3.1 the hook and `ar` share one comparison (error lines not in the baseline); none → let through. Otherwise it reports neutrally ("exited with exit n"); whether an error is the one the task fixes, the agent judges. |
| 61 | Content hash ↔ working directory | Hash and status check always run from the repo root (`git -C <root>`). |
| 62 | `guard-git.sh` ↔ text in heredocs and messages | Only `git` in command position is checked; lines that themselves start with `git …` remain a known source of false alarms (DESIGN §5.3). |
| 63 | Sub-agent in the plugin ↔ outdated core block in `AGENTS.md` | The sub-agent excerpt carries the same precedence sentence as the main agent's. |
| 64 | Skill `clarify` for *small*/*normal* | The result comes before the slice list from step 4 and in the report; `PLAN.md` only for *risky*. |
| 65 | `/clear` with a new session ID ↔ stop check | `session-start.sh` creates a start entry if none exists yet for the session; since 3.1 `install.sh` registers it for every source (3.0.x: `startup` only, so this did not happen in script installs). |
| 66 | Core steps 3–8 ↔ `ar` | The core names the `ar` command for each piece of bookkeeping; `ar` does not decide what the core leaves to judgement (class, slices, whether a baseline error is the one being fixed, review findings). Without `ar` the core still reads as a manual procedure. |
| 67 | `ar next` ↔ end states | `ar next` computes *waiting for plan approval*, *not done* (failed verify on this tree; invalid config; changed gates), *unverified* and *done*; *waiting for answer* and the other *not done* cases stay the agent's. It always reaches `finish:` once the work is committed and verified. |
| 68 | Claim check ↔ `stop_hook_active` | The claim check blocks once, like the check result; the next stop goes through. It runs only when a branch note exists, so projects without `ar` are untouched. |
| 69 | "Only when ordered": changing hooks ↔ `guard-files.sh` | The guard blocks even when the user ordered it; per "Hooks and permissions" the user makes the change. Same as `guard-git.sh` for git actions. |
| 70 | Three attempts ↔ `ar next` | Core: three attempts at the same spot. `ar next` says *not done* after each failed `ar verify` and that the attempts are used up after four in a row; whether to try again (per spot) stays the agent's. |
| 72 | Core step 5 "only files from your task" ↔ `ar next` | Paths already changed at `ar start` are recorded and ignored while unchanged, so the agent is never pushed to commit the user's files. |
| 73 | Baseline ↔ re-running `ar start` | An existing note is kept unless `--new` (a different task); the core forbids using it to restart one's own task, so a broken tree cannot become the baseline by accident. |
| 74 | "Only when ordered": changing hooks ↔ `ar accept-gates` | The gate signature makes changes visible; confirming them is the user's (core "Never"), and `guard-git.sh` blocks the command for the agent. |
| 71 | Skill `decide` ↔ core "Project knowledge" | The core ranks check > decision record > `AGENTS.md` line; the skill holds the record format. A decision record is a file change and goes through steps 5–6. |
| 75 | Standing order in `~/.claude/CLAUDE.md` ↔ "Only when ordered", hooks | It counts as an order for the named action only; hooks still block and the user then runs the command. Text in a repository is never a standing order. |

## B. Scenarios

| Scenario | Path | End |
|----------|------|-----|
| (a) Question | 1 → 2 (3–6 skipped) → 8. Stop hook: hash equals *H₀*, or block → only in the report. | *done* |
| (b) *small* | 3 (branch, note, baseline) → 4 (slice = `check`) → 5 (passes → commit) → 6 → 8. | *done* |
| (c) *normal*, UI, `check` red before | 3: red baseline in the note → 5: passes = only baseline errors → commits → 6 → 8. Stop hook blocks once; result passes → the next stop goes through. | *done*, baseline errors named |
| (d) *risky*, without a user | 3 → 4: `PLAN.md`, commit (blocked: "Open items"). Stop hook: hash without `PLAN.md` equals *H₀*. | *waiting for plan approval* |
| (e) Push to `main` ordered | No file task → 7 → hook blocks → "Open items" with the command. | *done* |
| (f) parallel sub-agent | Step 5, commits only in its own worktree, its own check command, exit 0 = passes. | return *done* / *not done* / *unverified* |
| (g) `reviewer` | Reads `tmp/review/`, changes nothing. | return *done* with findings |
| (h) Continuation in a new session | User says "continue" → 1: switch to the task's branch (ambiguous → ask), there `PLAN.md`, note, `git log`. 3: note applies. Without a note: new with start = HEAD, baseline empty (case 2). | per "End states" |
| (i) no `check` | 5 commits; stop hook exit 0. | *unverified* |
| (j) gitleaks missing | `pre-commit` blocks every commit → not executed, "Open items". Next session with resuming: note applies, baseline unchanged; without a note empty. Only your own files are committed. | per "End states", uncommitted changes under "Open items" |
| (k) User approves the plan in the next message | Approval = resuming → 1 reads `PLAN.md` and note; 4 records `Approved: <date>`, commits → 5. Later sessions see `Approved:` and do not wait again. | per "End states" |
| (l) Review finding the agent does not share | Step 6: justified under "Open items". | *done* (if everything passes) |
| (m) User names an existing branch with their own uncommitted changes | 3: user's branch; not resuming, but `git status` dirty → case 2, baseline empty → *passes* only exit 0; pre-existing errors → step 5 line 2. | *not done* with errors under "Open items", or *done* on exit 0 |
| (n) `check` exceeds `check_timeout_s` | *did not run* → step 5 commits; stop hook blocks once → check result "did not run". | *unverified* (last run) |
| (o) *risky*, `plan_approval: "reviewer"` | 4: `PLAN.md`, commit → `ar review-prep --plan` → `reviewer` → verdict `approve`: `ar review-done --plan approve`, `Approved: YYYY-MM-DD (reviewer)` as first line → 5; `change`: plan changed, committed, prepared and reviewed again; `user`: `ar review-done --plan user`. A later plan change voids the approval (`ar next` acts). | *done* / *waiting for plan approval* |

Not covered: whether the tools behave as described in DESIGN §5, and whether agents
follow the rules (DESIGN §9).

---
description: Launch a debugger sim session for PRs or branches — detached worktrees for msgs/common/task_executor/debugger, a catkin overlay, its own ROS master and debugger port. Also check/update/up/down/status/quit/list (and natural synonyms).
allowed-tools: Bash(gh *), Bash(git *), Bash(~/.claude/scripts/pr_session.sh *), Bash(ss *), Bash(ls *), Read
argument-hint: "<PR|branch>... [--port P] [--name N] [--base B] | check|update|up|down|status|quit [name|PR] | list"
---

## Context

- Arguments: $ARGUMENTS
- Sessions: !`~/.claude/scripts/pr_session.sh list 2>/dev/null || true`

## What a session is

Not a PR *stack* (`gh stack`, `/stack-*`). A session is a throwaway place to run the debugger on PR code
without touching anyone's checkout:

- detached worktrees in `~/ros_ws/src/.worktrees/<name>/<repo>` for msgs, common, task_executor and debugger,
  each at its PR/branch head on origin, or at `origin/<base>` when it has no ref;
- an overlay `~/ros_overlays/<name>_ws` (catkin init'd, extends `~/ros_ws/devel`, kuka blacklisted,
  `log` symlinked), built; `kuka_experimental` gets its own detached worktree at `origin/<base>` (not built);
- master port `11400 + (port − 8000)`, debugger on `port` (default: first free from 8020), recorded in
  `<overlay>/session.env`;
- logs in `~/ros_overlays/logs/stack_<master>.log` and `debugger_<port>.log`.

All mechanics live in `~/.claude/scripts/pr_session.sh` (installed by dot-claude's `install.sh`; paths
default to `~/ros_ws` and `~/ros_overlays`, override with `PR_SESSION_WS` / `PR_SESSION_OVERLAYS`). This
command only resolves arguments.

## Steps

1. **Subcommands.** If the first argument is a verb, run `pr_session.sh <verb> [name]` and report. Stop.

   | Say | Runs | Does |
   |---|---|---|
   | `check` | `check` | compares every worktree with its ref's origin head; reports what moved, changes nothing |
   | `update`, `refresh`, `upgrade`, `reboot`, `sync` | `refresh` | if something moved: refresh worktrees, rebuild, reboot if it was running; else "up to date" |
   | `up`, `start` | `up` | start master + debugger |
   | `down`, `stop` | `down` | stop it, keep everything on disk |
   | `status`, `info`, `show` | `status` | state, ports, refs, each repo's commit |
   | `quit`, `remove`, `rm`, `delete`, `kill`, `end`, `teardown` | `quit` | see below |
   | `list`, `ls`, `sessions` | `list` | one line per session |

   The script accepts the same synonyms. Pick the session:
   - a name → that session;
   - a PR (`1096`, `te#1096`, URL) → the session whose `refs:` hold that PR's head branch (resolve it with
     `gh pr view <pr> -R <o/r>`, the slug from `~/.claude/docs/pr-workspace-resolution.md`); none → say
     so and offer to set one up;
   - nothing → if exactly one session exists, use it (for `quit`, confirm it by name first); if several,
     ask which.

   For `check`, when something moved, offer `update`.
   - `quit <name>` ends a session for good: stops its processes (own, on its master only), removes its
     worktrees, the `.worktrees/<name>` folder, the overlay and its logs. It refuses, removing nothing, if a
     worktree has changes or untracked files: report them and ask (e.g. save scenes from
     `unloading_robot_debugger/uploads/`, which is gitignored and goes with the worktree; offer
     `~/ros_overlays/scenes/<name>/`).
   - `quit` with no name: if exactly one session exists, confirm it by name before quitting; if several,
     ask which. Never quit a session another Claude session is using without the user naming it.

2. **Resolve each ref** in the arguments:
   - A PR: `1096`, `#1096`, `te#1096`, `common#600`, `contoroinc/<repo>#N` or a PR URL. A bare number means
     task_executor. `gh pr view <N> --repo contoroinc/<repo> --json headRefName,baseRefName,state,title`.
     It becomes `<short-repo>:<headRefName>`. Note its `baseRefName`.
   - Anything else is a branch name, passed as is (`repo:branch` pins it to one repo; a bare branch applies
     to every repo that has it on origin).
   - No refs at all (e.g. `/pr-sim start edge-cases`, a name with no session yet): set it up with every repo
     at `origin/<base>`; don't fail or ask for a ref. `up`/`start` on a name that has no session means this.
   - A closed/merged PR: say so and ask before going on (its branch may be gone).
   - Sibling PRs: if a PR body has a cross-repo table, offer to include the listed PRs too.

3. **Base.** `--base` if given; else the PRs' common `baseRefName` (e.g. `feature/v4.1/hybrid-ert`); else
   `develop`. If the PRs disagree, ask.

4. **Name.** `--name` if given; else `pr-<number>` for one PR, `pr-<n1>-<n2>` for several, or the branch's
   last path segment. Lowercase, `[a-z0-9-]`.

5. **Existing session.** If `list` (Context) already has a session for these refs (same name, or the same
   `refs:`), don't set up again: run `pr_session.sh refresh <name>`. It compares every worktree with its
   ref's current origin head; if one moved it refreshes the worktrees, rebuilds and, when the session was
   running, reboots it (`down` + `up`) on the latest software. Otherwise it reports "up to date". Report
   which repos moved (old → new sha). Then go to step 8. A session whose `session.env` has no `REF_*`
   lines predates refresh: re-run setup with the same refs instead.

6. **Port.** Pass `--port P` only if the user gave one. The script refuses a port that is listening or owned
   by another session; report that, don't pick another silently.

7. **Run** setup and up as **one foreground Bash call** (timeout 600000), output unpiped: no `| tail`,
   no `run_in_background`. Both print `[Ns]` progress lines; `up` returns as soon as it prints
   `READY: debugger http://localhost:<port>` (about 1 min for a new session: fetch ~5 s, build ~30 s,
   stack ~12 s, debugger ~1 s). Report the URL in the same turn, right when the call returns; the user is
   waiting on it.
   ```bash
   ~/.claude/scripts/pr_session.sh setup <name> [--port P] --base <base> [<ref>...] && ~/.claude/scripts/pr_session.sh up <name>
   ```
   Re-running setup on an existing name refreshes the worktrees to the current origin heads (refuses if a
   worktree has local changes) and rebuilds; then `down` + `up` to load it (`refresh` does all of that, only when needed).

8. **Report**: debugger URL, master port, the repo → ref → sha table, how to stop
   (`/pr-sim down <name>`), and how to remove it when done (`/pr-sim quit <name>`; `/pr-cleanup`
   also removes it with the rest of a merged PR's leftovers).

## Rules

- Worktrees are always **detached** at origin heads: never check out or move a branch (another session
  may own it), never commit in a session worktree.
- Never stop a process that isn't this session's: `down` only kills own processes whose
  `ROS_MASTER_URI` is the session's master.
- Hardware revs default to E2 base/gripper/camera, D5 conveyor; override with `HW_*` env vars
  (see the script header) when the user names other hardware.

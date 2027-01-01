---
description: Clean up finished branches — current repo and branch plus matching sibling-repo branches, verified, then an interactive pick of worktrees, branches, remotes, stashes, plans and specs to delete.
allowed-tools: Bash(git *), Bash(gh *), Bash(ls *), Bash(rm *), Bash(rmdir *), Bash(rosnode *), Bash(kill *), Bash(~/.claude/scripts/pr_session.sh *), Bash(pwd), Bash(for *), Bash(readlink *), Bash(ps *), Bash(pgrep *), Read, Glob, Grep, AskUserQuestion
---

## Context

- Current directory: !`pwd`
- Directory contents: !`ls`
- Current branch: !`git branch --show-current 2>/dev/null || echo "(not a git repo)"`
- Sibling directories: !`ls -d ../*/ 2>/dev/null || echo "(none)"`
- Arguments: $ARGUMENTS

## Invocation forms

`/git-cleanup [<branch>] [--all] [--repo <name|path>]... [--dry-run]`: anchor on `<branch>` (default: the
current branch) plus its sibling-repo matches; `--all` sweeps every candidate in the current repo and
siblings; `--repo` restricts the scan (repeatable) — a name matches a sibling, a path (`~/dot-claude`,
or any argument that resolves to a git repo outside the siblings) targets that repo alone, with no
sibling scan; `--dry-run` reports only, never prompts or
mutates, and overrides everything else.

## Your task

A finished branch leaves a trail in every repo it touched: worktree, remote branch, stashes, plan/spec
under `docs/superpowers/`. Find it all, **verify the work is finished**, then remove what the user
selects. Nothing is removed for a branch that fails a hard block, whatever the user selected.

**Protected set** (never candidates, under any flag): the repo default, `main`, `master`, `develop`,
`release-candidate/*`.

## Step 1: Anchor on the current repo and branch

1. Current repo: a `--repo <path>` (or a bare argument that is a repo path or the name of a repo
   under `~`, e.g. `dot-claude` → `~/dot-claude`) wins: run every step there, `git -C <path>`, with
   no sibling scan. Else `git rev-parse --show-toplevel`. If none but the cwd's children are repos (a
   workspace root such as `~/ros_ws/src`), take the sibling set, the worktrees and the `-R` slugs from
   `~/.claude/docs/pr-workspace-resolution.md` and anchor on the repo(s) holding the named branch.
   Otherwise tell the user and stop.
2. Anchor branch: an explicit `<branch>` wins, else `git branch --show-current`. Resolve an argument
   against local branches:
   - **Exact name** → use it. **No exact match** → a unique substring match, unique match ignoring the type prefix, or single
     branch within small edit distance (`relese-cmd-expansion` → `fix/release-cmd-expansion`). Name
     it and **confirm before acting**.
   - **Several near-matches, or none** → list them and stop. Never guess silently.
3. Anchor is protected, or detached HEAD with no argument → no anchor. Say so explicitly and fall
   back to `--all` for this repo and its siblings.

Under `--all` the anchor still orders the report; it just doesn't restrict it.

## Step 2: Discover sibling repos

Scan `../*/` for repos (skip the current one); `--repo` restricts the set. In each, look for an
**exact** (same full name) or **fuzzy** (same slug, different type prefix, e.g. `feat/x` vs `fix/x`;
mark `~fuzzy`). The anchor plus its matches form one **work item** — the unit the user selects.
**Always report peers scanned with no match**, so clean is distinguishable from never-looked-at.

## Step 3: Refresh and classify

Per repo: `git fetch --prune origin` (`--prune` reveals branches GitHub already deleted). Default
branch: `gh repo view --json defaultBranchRef -q .defaultBranchRef.name`, else whichever of
`develop`/`main`/`master` exists locally. Under `--all`, candidates are all local branches minus the
protected set.

```bash
gh pr list -R <o/r> --head <branch> --state all --json number,state,mergedAt,url,baseRefName  # primary; sees squash/rebase merges
git branch --merged <default>                                                      # covers merges without a PR
```

PR `MERGED` **or** branch is an ancestor of default → **MERGED** (verify it). PR `OPEN`, or no PR
and not an ancestor → **UNMERGED** (offered separately, Step 7).

- A PR merged into a **feature branch** (stack base such as `feature/<x>`) still counts as MERGED:
  use its `baseRefName` wherever `<default>` appears (ancestry, "behind" counts, report). Such
  feature branches are protected while they have open PRs; never offer them.
- `[origin/<branch>: gone]` in `git branch -vv` hints the PR merged and GitHub deleted the branch.
- A PR reading `OPEN` whose remote branch is gone is likely mid-merge (siblings merge seconds
  apart): re-query before calling it UNMERGED.
- **`gh` unavailable or unauthenticated** → ancestry only; say so loudly at the top of the report.
  It misses squash merges, so more branches land in UNMERGED than belong there.

**Anchor is the current HEAD** — its verdict decides, not the checkout. **CLEAN** → offer it; the option states you will switch to the default branch, fast-forward it,
then delete. **UNMERGED** or failed a hard block → never offer it.

Other branches checked out in a worktree are freed by removing that worktree.

## Step 4: Verify no follow-up is needed

All four checks on every MERGED branch, in every repo of the work item. **Hard blocks 4.1 and 4.2
also run on UNMERGED candidates**; one that fails is never offered, not even behind ⚠.

### 4.1 Commits pushed after the merge — HARD BLOCK

Not `git log <default>..<branch>` — after a squash merge that flags everything. Compare against the
head GitHub merged, taking the **most recent** merged PR if the branch was reused:

```bash
gh pr list -R <o/r> --head <branch> --state merged --json number,headRefOid,mergedAt \
  --jq 'sort_by(.mergedAt) | last'
git log <headRefOid>..<branch> --oneline    # commits the merge did not include
```

Non-empty → list them and **block**. Empty → **pass**, even if the tip differs from `headRefOid`
(the branch is just behind; never block on tip inequality). Ancestry-merged with no PR → passes.

### 4.2 Dirty worktree or unpushed work — HARD BLOCK

In the branch's worktree (`git worktree list --porcelain`):

```bash
git status --porcelain                             # uncommitted or untracked
git rev-list --count origin/<branch>..<branch>     # local commits not on origin
```

Either non-empty → **block**. Exception: an untracked **symlink resolving outside the worktree**
(e.g. `uploads -> <main checkout>/uploads`) holds no work — list it, don't block. On removal, `rm`
the link (never its target), then `git worktree remove` without `--force`.

### 4.3 Unresolved review threads — NEEDS FOLLOW-UP

```bash
gh api graphql -F pr=<N> -f owner=<owner> -f repo=<repo> -f query='query($owner:String!,$repo:String!,$pr:Int!){
  repository(owner:$owner,name:$repo){pullRequest(number:$pr){reviewThreads(first:100){
  nodes{isResolved path line comments(first:1){nodes{author{login} body url}}}}}}}'
```

Any `isResolved: false` → report each with file, line and link; mark the row NEEDS-FOLLOW-UP.

### 4.4 Open linked issues and new TODOs — ADVISORY

- `Closes #N` / `Fixes #N` / bare `#N` in the PR body → `gh issue view <N> --json state`.
- `TODO` / `FIXME` / `XXX` / `HACK` the branch's diff **added**.

Warnings only; never block.

### Verdicts

Per repo, not per work item.

| Verdict | Meaning |
|---|---|
| **CLEAN** | Merged, both hard blocks pass, no unresolved threads → selectable |
| **NEEDS-FOLLOW-UP** | Merged but failed a block or has unresolved threads → locked, never deleted |
| **UNMERGED** | Merge not established or PR open → only via the ⚠ prompt, only if both hard blocks pass |

A work item with mixed verdicts is **partially selectable**: CLEAN rows go, NEEDS-FOLLOW-UP rows are
excluded and reported as such. Selecting the item never overrides a row's hard block.

## Step 5: Discover artifacts

For CLEAN rows, and UNMERGED rows the user later confirms.

- **Worktree**: `git worktree list --porcelain`, matched by branch. **Local branch**: the branch.
  **Remote branch**: `git ls-remote --heads origin <branch>`; absent → "already deleted".

**Work-item folders** (`.worktrees/<item>/<repo>`): every worktree in one belongs to the item, even
branchless ones (e.g. a detached checkout pinned for an overlay). List them all (`git -C <dir>
rev-parse --git-common-dir` names the owning repo); `rmdir` the folder once empty.

**Worktree dependents** — things outside git that break once the worktree is gone:
- catkin overlays whose `src/` symlinks resolve into it (`~/ros_overlays/*/src/*`, `readlink -f`);
- processes whose cwd, args or env point there or at such an overlay (`/proc/<pid>/cwd`,
  `/proc/<pid>/cmdline`, `ROS_WS` / `ROS_PACKAGE_PATH` / `ROS_MASTER_URI` in `/proc/<pid>/environ`),
  e.g. a sim stack plus its debugger app;
- logs those processes wrote (e.g. `~/ros_overlays/logs/*<port>*`).

Classify each process and say which:
- **Live stack**: its master is up and the node is registered with this pid
  (`ROS_MASTER_URI=<uri> rosnode info <name>` shows `Pid: <pid>`).
- **Orphan**: parent is `systemd --user` or init, and not registered with the master now on that
  port (no node, different pid, or master started after it). Usually test leftovers; never call
  them "a stack on port N".

Offer each dependent as its own artifact type. Stop processes before removing the worktree or
overlay — by their own master port only (never another stack's), orphans by pid only. rospy ignores
SIGTERM: SIGINT, wait ~5 s, SIGKILL the rest, confirm gone. If a dependent must survive (a live
stack to keep), offer **detaching** instead: `git -C <wt> switch --detach origin/<base>` frees the
branch and keeps the files.

**Session leftovers**: `/pr-sim` sessions whose refs include the branch or PR
(`~/.claude/scripts/pr_session.sh list`, `REF_<repo>` in `<overlay>/session.env`) → remove with
`pr_session.sh quit <name>` (stops its stack, removes worktrees, overlay and logs), not by hand.

**Backup branches**: local `backup/<slug>-*` (pre-rebase copies) belong to the item. Never on the
remote, unmerged by nature → ⚠ prompt with each one's commit count and date. `backup/*` tags: list
them separately from branches.

**Plans/specs/handoffs**: in `docs/superpowers/{plans,specs,handoffs}/*.md` of each repo and the workspace root, a file is a candidate if its
content names the branch, its filename slug overlaps the branch slug, or it mentions the merged PR
number. Propose deletion only if also **done** (every checkbox `[x]`, or explicitly DONE); otherwise
report and keep.

**Stashes**: attribute only when the subject is `WIP on <branch>:` / `On <branch>:` **and** the base
commit is reachable from the branch. One signal alone → report, never propose (drops are
unrecoverable).

## Step 6: Report

Anchor first, then the rest; one block per work item:

```
Anchor: feat/gripper-zones  (task_executor, on develop)
Scanned siblings: unloader_msgs ✓  perception — no match

### feat/gripper-zones — CLEAN in 1 of 2 repos
| Repo | PR | Verdict | Worktree | Remote | Plans/Specs | Stashes |
|---|---|---|---|---|---|---|
| task_executor | #412 merged 3d ago | CLEAN | ../wt-gripper | present | plans/2026-07-02-gripper-zones.md | — |
| unloader_msgs | #31 merged | NEEDS-FOLLOW-UP | — | present | — | — |
      └ 3 unresolved review threads: msgs/Grip.msg:14, :22, :30 → <urls>

### UNMERGED — offered separately (1)
| Repo | Branch | Why | State |
|---|---|---|---|
| task_executor | wip/teleop | PR #420 open | 3 commits, 1 unpushed |
```

Every flagged row carries repo, branch, PR number, `file:line`, sha — enough to act without
re-querying.

**`--dry-run` stops here.**

## Step 7: Interactive selection

`AskUserQuestion`, `multiSelect: true`, one option per **work item** (not per repo); the description
names its repos and artifact counts.

- 4 options × up to 4 questions = 16 per round; more → another round, most relevant first.
- **Order:** anchor's item, other merged items (`--all` only), unmerged last.
- **UNMERGED never shares a question with CLEAN.** Own question, labels prefixed `⚠`, descriptions
  stating what would be lost (commit count, unpushed count, open PR). Only those that passed both
  hard blocks, never the current HEAD. Call one **superseded** only with evidence in the
  description: files/symbols carrying its work on the base now, checked by content
  (`git show origin/<base>:<file> | grep <symbol>`), since ancestry and subjects miss after squash or
  rename.
- NEEDS-FOLLOW-UP rows appear in the report only.

Then ask for **artifact types** across the selection — worktrees, local branches, remote branches,
plans+specs — defaulting to all; stashes are not in this list. Only one type present → skip the
question, state what will run.

**Two extra confirmations after selection:**

1. **Unmerged branches**: list them by name with commit counts and get an explicit yes —
   deleting needs `-D`, discarding commits that exist nowhere else.
2. **Stashes**: show `git stash show --stat <ref>` for each, then ask.

**Wait for each response before touching anything.**

## Step 8: Execute

Per repo, in this order:

0. Selection includes the current HEAD → `git checkout <default>`, then
   `git merge --ff-only origin/<default>`.
1. `git worktree remove <path>` (before branch deletion).
2. `git branch -d <branch>`. A squash-merged branch with upstream gone fails `-d`; if its 4.1 list
   was empty, `-D` loses nothing — use it and say why. Otherwise `-D` only for confirmed unmerged
   branches.
3. `git push origin --delete <branch>` — skip if the remote is already gone.
4. `rm` approved plan/spec files.
5. `git stash drop <ref>` — last, only confirmed stashes.

A failed step skips the rest **for that repo only**; other repos and items continue.

## Step 9: Summary

Three lists: deleted (per work item and repo); kept, and why; **follow-ups still owed** (from
NEEDS-FOLLOW-UP rows).

## Rules

- Read-only until the user selects.
- NEVER delete a protected branch, or a row that failed a hard block — even if its item was selected.
- NEVER delete an unmerged branch without its own explicit, named confirmation.
- NEVER offer the current HEAD when UNMERGED or blocked; a CLEAN one only with the switch stated.
- Hard blocks 4.1 and 4.2 apply to unmerged candidates too.
- `git branch -d` for merged branches; `-D` only when 4.1 proved every local commit is in the merged
  head. Any other `-d` refusal → report why and ask.
- Stashes always need their own confirmation.
- Delete remote branches on `origin` only.
- Read a plan or spec in FULL before proposing it — never classify on filename alone.
- Report sibling repos scanned with no match.
- `--dry-run` never prompts and never mutates.

## Out of scope

- The stacked-PR step chain — `/stack-*` owns that lifecycle.

---
description: Merge a PR and its sibling-repo PRs safely — work out the set, the order, stacked parents and rebases, check each is mergeable, preview the plan, merge on your go-ahead, then clean up.
allowed-tools: Bash(git *), Bash(gh *), Bash(jq *), Bash(ls *), Bash(for *), Bash(cd *), Bash(pwd *), Bash(test *), Read, Glob, Grep
argument-hint: "[PR number | URL | branch] [check]"
---

## Context

- Current directory: !`pwd`
- Current branch: !`git branch --show-current 2>/dev/null || echo "<not a git repo>"`
- Arguments: $ARGUMENTS — optional PR or branch (default: the current branch, or the PR reviewed earlier in this conversation), and optional `check`

## What this does

Answers "can I merge, and how?" for one change that may span several repos, and then merges it.
Read-only until the user confirms the plan in Step 5. Merging is outward and hard to undo: nothing
is merged, force-pushed, retargeted or deleted before that confirmation.

With `check` (any position, case-insensitive), run Steps 1–5 read-only and stop after the preview:
no `AskUserQuestion`, no merge. End by giving the merge command(s) and asking whether to merge.

For a `gh stack` stack (`gh stack view --json` exits 0), stop and hand off to `/stack-merge`: it owns
merging those. For "what's left before this can merge" without merging, `/pr-next` is lighter.

## Step 1 — Find the set

1. Branch = the argument's head branch, else the current branch. On a protected branch (`develop`,
   `main`, `master`, `release-candidate/*`, `feature/*` trunks) or detached HEAD, ask which PR.
2. Siblings: every repo in the workspace with a local or `origin/` branch of the same name — repos,
   worktrees and `-R` slugs from `~/.claude/docs/pr-workspace-resolution.md` — plus repos outside
   the workspace named in the PR bodies (e.g. cloud-platform). Per repo:
   `gh pr list -R <owner/repo> --head <branch> --state all --json number,state,isDraft,baseRefName,headRefOid,url,body`.
3. A sibling branch with commits but no PR has no CI and can't merge: report it as a blocker.
4. Already-merged siblings (including ones merged via an autosync) drop out of the set; say so.

## Step 2 — Find each PR's base and what it is stacked on

For each PR, classify its base:

| Base | Meaning | What merging needs |
|---|---|---|
| `develop` / `main` | trunk | nothing extra |
| `release-candidate/*` | release | title has the `[vX.Y]` prefix; after merge, develop gets it via `/release-backmerge` — don't merge it into develop separately |
| `feature/*` | long-lived feature trunk | test workflows may not run for this base (Step 3) |
| another PR's head branch | **stacked on a parent PR** | the parent merges first (Step 4) |

For a stacked PR, also check that every sibling sits on the parent's companion in its repo (same
parent branch name). CI checks out dependency repos by matching branch name, falling back to the
base: a sibling left on the trunk makes CI build the wrong set.

## Step 3 — Check each PR

| # | Check | How | Blocks? |
|---|---|---|---|
| 1 | Open, not draft | `state`, `isDraft` | yes |
| 2 | Up to date, no conflicts | `mergeable`, `mergeStateStatus`, `git rev-list --count HEAD..origin/<base>`, `git merge-tree --write-tree HEAD origin/<base>` | yes: `/git-rebase` |
| 3 | CI green on the current head | `statusCheckRollup`; checks still running → wait | yes |
| 4 | Tests actually ran | read the repo's `.github/workflows/*` `pull_request.branches`: if the base isn't listed (often `feature/*` or a parent PR branch), only lint ran. Say what local runs cover it, or offer a manual `workflow_dispatch` (needs the user's OK, and same-named dependency branches) | ask |
| 5 | Review | `reviewDecision`, required reviews (`mergeStateStatus` BLOCKED), unresolved threads (graphql `reviewThreads { isResolved }`) | yes if required |
| 6 | Description current | PR body's base, stacking, test counts and merge notes match the commits | fix first |
| 7 | Overlap with other open PRs | for open PRs into the same base touching the same files, `git merge-tree --write-tree --name-only HEAD origin/<their head>`; list conflicts and who owns that branch | no, but tell the owner (Step 6) |
| 8 | Temporary CI branches | same-named branches created only so CI picks the right dependency (e.g. a msgs branch) | no; delete after (Step 6) |

GitHub's `MERGEABLE`/`CLEAN` is not a test result: with no required checks it says CLEAN even when
the test workflow never ran.

## Step 4 — Work out the order

1. **Parents first.** A stacked PR merges after its parent. Two ways, the user picks:
   - **Merge into the parent's branch** before the parent lands: one merge into the trunk later, but
     the parent's diff and review grow by this change. Only with the parent owner's agreement.
   - **Wait for the parent to land** (the usual): after it merges, rebase this branch onto the trunk,
     dropping the parent's old commits:
     - parent **squash-merged**: `git rebase --onto <squash commit> <parent's last head>`, then check
       `git diff <old pushed head> HEAD` is empty when the squash tree equals the parent's last head
       (then no re-test is needed);
     - parent merged with a merge commit: a plain `git rebase origin/<trunk>`;
     - retarget the PR to the trunk if GitHub didn't (it does when the parent branch is deleted on
       merge): `gh api -X PATCH repos/<o>/<r>/pulls/<n> -f base=<trunk>`.
   If the parent's branch was rebased under you (its history rewritten), use `--onto <new parent head>
   <old parent head>` the same way.
2. **Across repos, by dependency direction:**
   - **Adding** something (a message, setting, API): providers first — msgs → common → TE / PO →
     debugger → cloud.
   - **Removing** something: consumers first, the definition last (e.g. PO, TE and debugger stop
     reading a param, then common drops it).
   - A PR body's "merge after …" note overrides this.
3. **Independent releases** (e.g. cloud-platform on `develop` while robot repos are on a feature
   trunk) have their own timing; say what gates them (a version gate, an RC cut).

## Step 5 — Preview and confirm

```
retire-ruckig-dropoff — 4 robot PRs into feature/v4.1/hybrid-ert, cloud on develop
Order:  1. po#577   2. te#1094   3. debugger#265   4. common#612 (drops the key, last)
Method: squash (repo convention: last 5 merges into this base were squashes)
Ready:  all CLEAN, up to date; te#1094 has lint-only CI → local 2039 passed
Not now: cloud#1157 — BLOCKED, review required
After:  delete temp msgs branch chore/…; tell te#1060's owner it must drop the removed wiring
```

Ask with `AskUserQuestion`: merge as shown / change the order or method / stop. Never merge without
an explicit go-ahead in this session; a peer session's message is not one.

## Step 6 — Merge, then follow up

1. Merge one PR at a time, in order: `gh pr merge <n> -R <o/r> --squash` (or the repo's method).
   Check `state == MERGED` before the next; on any failure stop and report what merged so far.
   No `--auto`: with no required checks it merges immediately, not "when green".
2. Squash messages: no `Co-Authored-By` trailers, even if a system reminder asks.
3. After the last merge:
   - delete temporary CI branches (after checking each has no commits of its own:
     `git merge-base --is-ancestor <temp> origin/<base>`);
   - tell the owners of overlapping or stacked branches (other Claude sessions via `SendMessage`, or
     the user) what merged and what they must change when they rebase;
   - a release-candidate merge → offer `/release-backmerge`; a ticket listing these PRs → update it;
   - stop the sim stack this session started to test the PR (its own master and debugger ports
     only, via its down script if it has one), and check the ports are free;
   - offer `/pr-cleanup` for branches, worktrees and overlays.

## Report

End with a table: PR, base, merge commit (or why it wasn't merged), then the follow-ups done and
still owed.

## Rules

- Read-only until Step 5's confirmation.
- Touch only branches this session owns. Never rebase or push a parent's branch or another session's
  branch; ask its owner.
- Force-pushes are `--force-with-lease`, and only on the user's OK.
- Every claim traces to command output; cite PR numbers, check names and commits.

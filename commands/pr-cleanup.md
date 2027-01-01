---
description: Clean up after one merged PR and its sibling-repo PRs — worktrees, local and remote branches, temporary CI branches, backups, plans/specs, overlays, processes and session leftovers — verified, then removed on your go-ahead.
allowed-tools: Bash(git *), Bash(gh *), Bash(jq *), Bash(ls *), Bash(rm *), Bash(rmdir *), Bash(rosnode *), Bash(kill *), Bash(~/.claude/scripts/pr_session.sh *), Bash(pwd), Bash(for *), Bash(readlink *), Bash(ps *), Bash(pgrep *), Bash(du *), Read, Glob, Grep, AskUserQuestion
argument-hint: "[PR number | URL | branch] [--dry-run]"
---

## Context

- Current directory: !`pwd`
- Current branch: !`git branch --show-current 2>/dev/null || echo "<not a git repo>"`
- Arguments: $ARGUMENTS

## What this does

`/git-cleanup` scoped to **one PR's work item**: the PR, its same-branch PRs in sibling repos, and
everything they left behind. Nothing else in the workspace is scanned or offered. For sweeping every
finished branch, use `/git-cleanup --all`.

The checks, artifact discovery, execution order and rules are `/git-cleanup`'s
(`~/.claude/commands/git-cleanup.md`): read it and apply the sections named below exactly. This file
only says how the scope is chosen and what extra a PR leaves behind.

## Step 1 — Pick the PR

In order, the first that applies:

1. The argument: a PR number (in the current repo), a PR URL, or a branch name.
2. The current branch, if it isn't protected (`main`, `master`, `develop`, `release-candidate/*`,
   `feature/*` trunks).
3. The PR this conversation worked on or merged (e.g. via `/pr-merge`). Name it and confirm.
4. Otherwise ask which PR. Never fall back to a sweep.

Resolve it to its **head branch** and repo: `gh pr view <pr> -R <o/r> --json number,headRefName,baseRefName,state,url`
(the slug from `~/.claude/docs/pr-workspace-resolution.md`; a URL carries its own repo).

## Step 2 — Build the work item

- **Sibling PRs:** every repo in the workspace with a PR from the same head branch
  (`gh pr list -R <o/r> --head <branch> --state all`), the repos and their `-R` slugs taken from
  `~/.claude/docs/pr-workspace-resolution.md`, plus repos the
  PR bodies name outside the workspace (e.g. cloud-platform, with its worktree under `~/worktrees/`).
- **Stacked parents/children:** a sibling whose base is this branch, or this PR's base being another
  PR's branch. Report them; they are separate work items and are not cleaned here.
- Report scanned repos with no match, as `/git-cleanup` Step 2 requires.

## Step 3 — Classify and verify

Apply `/git-cleanup`'s **Step 3** (classification, using each PR's `baseRefName`, which may be a
`feature/*` trunk) and **Step 4** (4.1–4.4 and the verdicts) to every repo of the work item.
An **open** sibling PR (e.g. a cloud PR still in review) makes that row UNMERGED: report it, never
offer it, and leave its worktree.

## Step 4 — Discover artifacts

Everything in `/git-cleanup`'s **Step 5** (worktrees and work-item folders, local and remote branches,
plans/specs/handoffs, stashes, worktree dependents, session leftovers, backup branches), limited to
this work item. Also look for what merging the PR left behind:

| Artifact | How to find it |
|---|---|
| Temporary CI branches | same-named branches in dependency repos with no PR (`git ls-remote --heads origin <branch>`; `gh pr list -R <o/r> --head <branch>` empty), made only so CI checks out the right dependency. Offer one only if it has no commits of its own: `git merge-base --is-ancestor <temp> origin/<base>` |
| Parent-companion test checkouts | detached worktrees of the parent PR's branches made to test against (e.g. under the scratchpad), whose parent has merged |
| Other worktrees on the branch | `git worktree list --porcelain` in each repo, matched by branch, wherever they live (`src/.worktrees/<slug>/`, `~/worktrees/<repo>-<slug>`) |
| Memory notes | the project memory note for this PR (`~/.claude/projects/*/memory/project_*.md` naming the PR or branch): never deleted, but offer to mark it merged and cleaned up |

## Step 5 — Report, select, execute

- Report as `/git-cleanup` **Step 6** does, one block for this work item, with the "not offered" rows
  (open sibling PRs, stacked parents/children) and why.
- `--dry-run` stops here.
- Select as in `/git-cleanup` **Step 7**: usually a single work item, so a single-select ("Clean up
  <branch> (<repos>, <counts>)" vs "Report only"), then the artifact types present (worktrees, local
  branches, remote branches, temporary CI branches, plans/specs, session leftovers). Stashes and
  unmerged rows keep their own confirmations.
- Execute in `/git-cleanup` **Step 8**'s order. Temporary CI branches go with the remote branches.
  Update the memory note last, if the user agreed.

## Step 6 — Summary

`/git-cleanup` **Step 9**'s three lists. Under follow-ups, also list what stays open for this PR: open
sibling PRs, owed robot tests or release notes from the PR body, and owners of stacked or
overlapping branches still to be told.

## Rules

All of `/git-cleanup`'s **Rules**, plus:
- Only this PR's work item. Anything else found on the way is mentioned, never offered.
- A branch some other session owns (another stack branch, a parent PR) is never touched, even if
  it looks finished.

---
description: Rebase the current branch on its PR's base (or a given base, e.g. develop or hybrid-ert) and force-push with lease.
allowed-tools: Bash(git *), Bash(gh *), Bash(cd *), Bash(ls *), Bash(for *), Read, Glob
argument-hint: "[base] [repo|all]"
---

## Context

- Current directory: !`pwd`
- Directory contents: !`ls`
- Arguments: $ARGUMENTS (optional: base branch, repo name, or "all")

## Workspace detection

Detect the workspace mode before proceeding:

1. **Single-repo mode**: The current directory contains a `.git` folder → operate on this repo directly.
2. **Multi-repo mode**: The current directory does NOT contain `.git`, but has subdirectories that do → resolve which sub-repo(s) to operate on.
3. **Error**: Neither condition is met → inform the user and stop.

## Your task

Rebase the current feature branch on its base and push.

**Base**, first match wins:
1. An argument that names a branch on `origin`: exact (`git ls-remote --exit-code --heads origin <arg>`),
   else a unique substring of a remote head — `/git-rebase hybrid-ert` → `feature/v4.1/hybrid-ert`.
   Several matches → ask. A leading `onto`/`off` word is ignored.
2. The open PR's base: `gh pr view -R <o/r> --json baseRefName -q .baseRefName` (the slug from
   `~/.claude/docs/pr-workspace-resolution.md`; bare `gh` has no repo at a workspace root).
3. The repo default branch (`develop`, `main` or `master`).

Say which base was picked and why before rebasing. In multi-repo mode resolve it per repo.

### Step 0: Find the right repo(s)

**Single-repo mode:** Use the current directory. Skip repo resolution.

**Multi-repo mode:**
1. If the user provided a repo name (an argument that is not the base), resolve it (try exact match, then substring match against subdirectory names).
2. If "all", find all sub-repos on the same branch name and process each.
3. If no argument, use the current working directory if it's inside a sub-repo, otherwise ask.

### Step 1: Preconditions

1. Verify the working tree is clean. If not, **stop and warn**.
2. Note the current branch name.
3. `git fetch origin <base-branch>`

### Step 2: Rebase

```bash
git rebase origin/<base-branch>
```

If the base itself was rewritten (e.g. a parent PR was squash-merged), plain rebase replays the
parent's commits. Detect it (the branch carries commits already in `origin/<base-branch>` by content)
and use `git rebase --onto origin/<base-branch> <old-parent-tip>` instead; say so.

**If a conflict occurs:**
1. Stop and report which files conflict.
2. Do NOT auto-resolve.
3. Print instructions for manual resolution.

### Step 3: Push

```bash
git push --force-with-lease
```

**Always use `--force-with-lease`**, never `--force`.

### Step 4: Summary

```
Rebased <branch> on <base> (<why>) in <repo>
Old HEAD: <old-hash>
New HEAD: <new-hash>
Dropped commits (if any): <list>
```

## Rules

- NEVER use `git push --force`. Always use `--force-with-lease`.
- If the working tree is not clean, **refuse to proceed**.
- If a conflict occurs, **stop and report**. Do not auto-resolve.
- Always `git fetch origin` before rebasing. Never rebase on a local branch ref — always use `origin/<base-branch>` to avoid stale references.
- When squashing commits during a rebase, first rebase on `origin/<base-branch>`, then `git reset --soft HEAD~N` (where N = number of commits on the branch). **Never use `git reset --soft <branch-name>`** — if the local ref is stale, unrelated changes from other merged PRs will contaminate the squash.

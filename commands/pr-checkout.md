---
description: Check out a PR or branch locally in the main ros_ws checkouts — every sibling repo that has the branch, freeing it from any worktree first, fast-forwarded to origin. Optional base for the other repos.
allowed-tools: Bash(git *), Bash(gh *), Bash(ls *), Bash(for *), Bash(cd *), Bash(pwd), Bash(test *), Read, Glob, AskUserQuestion
argument-hint: "[PR | URL | branch] [--others develop|<base>]"
---

## Context

- Current directory: !`pwd`
- Current branch: !`git branch --show-current 2>/dev/null || echo "<not a git repo>"`
- Arguments: $ARGUMENTS

## Goal

"Checkout locally": put the PR's code in the user's **main** checkouts under `~/ros_ws/src/<repo>` (not a
worktree, not `/pr-sim`) so they can run it in their own debugger/stack.

## Steps

1. **Branch.** From the argument (PR number/URL → `gh pr view <pr> -R <o/r> --json headRefName,baseRefName`; a URL carries its own repo), else the
   current branch's PR, else the branch the conversation is working on. Ambiguous → ask.
2. **Repos.** `git fetch origin` in every repo of the workspace root (`~/.claude/docs/pr-workspace-resolution.md`); pick those whose `origin` has the
   branch. Optionally `--others <base>`: put the remaining product repos (msgs, common, task_executor,
   debugger) on `origin/<base>` too.
3. **Pre-checks per repo** — report all of them before changing anything:
   - dirty tree → stop for that repo and ask (stash / commit / skip); never discard;
   - a worktree has the branch checked out (`git worktree list --porcelain`) → if it is clean and has no
     unpushed commits, `git worktree remove` it; else ask;
   - local branch diverged from origin → ask (reset to origin / keep local).
4. **Checkout.** `git switch <branch>` (create tracking from `origin/<branch>` if missing), then
   `git merge --ff-only origin/<branch>`.
5. **Report** one line per repo: `repo  old-branch → branch @ <sha> (<n> new commits)`, plus repos left
   alone. Note when msgs or C++ changed (`catkin build` needed) or when a running debugger/stack needs a
   restart to pick the code up.

## Rules

- Main checkouts only; never touch another session's worktree that is dirty or ahead.
- Never `reset --hard`, `stash drop`, or force anything without an explicit go-ahead.

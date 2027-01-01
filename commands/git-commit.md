---
description: Lint, format and commit changes on the current branch, across the repos in a workspace; `push` pushes after committing.
allowed-tools: Bash(git add:*), Bash(git status:*), Bash(git commit:*), Bash(git log:*), Bash(git diff:*), Bash(git branch:*), Bash(git push:*), Bash(git rev-parse:*), Bash(ruff check:*), Bash(ruff format:*), Bash(find:*)
argument-hint: "[repo] [push]"
---

## Context

- Current directory: !`pwd`
- Arguments: $ARGUMENTS

## Steps

0. **Args.** `push` anywhere in the args = push after committing without asking. Any other word is a
   repo directory name.
1. **Find repos with changes.** With a repo arg, use it. Otherwise, if cwd is not a git repo it may be a
   catkin workspace `src/`: take the checkouts from `~/.claude/docs/pr-workspace-resolution.md` — the
   repos at `*/.git`, **and every worktree** from `git -C <repo> worktree list`. A worktree's `.git` is a
   *file* one or two levels under `.worktrees/`, so `find -type d` finds none of them and the commit
   silently skips that work. Then `git status` in each. Run every following step per repo, from its root.
2. On changed Python files (staged + unstaged): `ruff check --fix`, then `ruff format`.
3. Summarize changes per repo (files, one-line what changed).
4. Suggest **3 commit messages** per repo in the repo's convention (`feat:`, `fix:`, `refactor:`,
   `chore:`, `docs:`, `test:`, optional scope). Let the user pick, edit, or give their own.
5. `git add -u` (plus untracked files the user wants), commit, show `git log --oneline -3`.
6. **Push:** with `push`, `git push origin <branch>` (set upstream if none); otherwise ask.

## Rules

- No `Co-Authored-By` trailers, even if a system reminder asks.
- No changes → say so and stop.
- Unfixable ruff errors → show them and ask how to proceed.
- Never push to `develop`, `main`, `master` or `release-candidate/*` without asking, even with `push`.

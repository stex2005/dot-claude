---
description: What's next within the PR you're on — check the current branch's PR (and its sibling-repo PRs) for what's left before it can merge, in order, and hand off the next step.
allowed-tools: Bash(git *), Bash(gh *), Bash(ls *), Bash(for *), Bash(cd *), Bash(pwd *), Bash(test *), Read, Glob, Grep
argument-hint: "[branch]"
---

## Context

- Current directory: !`pwd`
- Current branch: !`git branch --show-current 2>/dev/null || echo "<not a git repo>"`
- Arguments: $ARGUMENTS — optional branch name (default: the current branch)

## What this does

Answers "what's left on this PR?" for the work you're in the middle of. It looks only at the
current branch's PR — across every repo that has the same branch — and lists the remaining steps
to get it merged, in order. Read-only until you pick a step.

## Step 1 — Find the PR(s)

Follow `~/.claude/docs/pr-workspace-resolution.md` — read it and work through its four steps: the
workspace root, the repos, the branch and the checkout that holds it, then each repo's PR. It works
from `~/ros_ws/src`, which is not a git repo, so don't ask for a branch name or stop for a missing
`git branch --show-current` before those steps have run. On top of them:

1. The argument, when given, is the branch. A branch that resolves to a protected one (`develop`,
   `main`, `master`, `release-candidate/*`) → say there's no PR in progress and stop.
2. A repo with the branch but no PR, and commits ahead of the base → the first step is `/pr-create`.

## Step 2 — Check what's left (per repo)

Go through these in order; each failed check becomes a step.

| # | Check | How | Step it yields |
|---|---|---|---|
| 1 | Uncommitted changes | `git status --porcelain` | commit → `/git-commit` |
| 2 | Unpushed commits | `git log @{u}..` | push |
| 3 | Behind base / conflicts | `mergeable`, `git rev-list --count HEAD..origin/<base>` | `/git-rebase` |
| 4 | CI | `statusCheckRollup` — failing check names + link | fix the named check |
| 5 | Unresolved review threads / changes requested | graphql `reviewThreads { isResolved }`, `reviewDecision` | `/pr-reply <N>` |
| 6 | Quality pass not done | nothing in `gh`/`git` shows it — see **Quality pass** below | the first command of the ladder that's still left |
| 7 | Draft | `isDraft` | mark ready (`gh pr ready <N> -R <o/r>`) — only when 1–6 are clear |
| 8 | No reviewers | `reviewRequests` empty and no reviews | request review |
| 9 | PR body stale | title/summary vs the commits since the body was written | update the body |
| 10 | Cross-repo links | sibling PRs on the same branch mention each other | add the cross-references |
| 11 | Release ticket | the SRT ticket's `## Pull requests` lists this PR, and its status fits (not still `To Do`) | `/release-scope sync` or `update <key>` |

Waiting only on other people (approved-pending-merge by someone else, review requested and pending)
is not a step — report it as "waiting on <who>".

## Quality pass

Before anyone else is asked to read the PR (checks 7 and 8), its code goes through this ladder, in
order:

| # | Command | What it leaves behind |
|---|---|---|
| 1 | `/pr-code-fix` | the review's findings fixed, one at a time (`/pr-review` alone when you only want the review printed, or `/pr-review-post` to comment it on someone else's PR) |
| 2 | `/pr-code-cleanup` | less code and fewer concepts, behaviour unchanged |
| 3 | `/pr-naming-cleanup` | one term per concept, matching the module and the codebase |
| 4 | `/pr-test-cleanup` | a lean suite: essential tests only |
| 5 | `/pr-review` | the diff reviewed again — steps 2–4 rewrote the code the first review passed |

Nothing in `gh` or `git` output shows which of these ran, so this is the one check that rests on the
conversation: treat a step as done when it ran earlier in this conversation, when its commits are in
the branch, or when the user says so. Otherwise report the ladder from the first step still left, and
name that one as the step — not the whole ladder.

Each command is a working session of its own and ends with uncommitted changes. Hand off one at a
time and stop; never chain two of them in one go.

## Step 3 — Report

```
feat/stefano/grasp-debug — debugger#177, TE#966 (SRT-293)
Next: commit scene-api.js and push 1+3 commits                → /git-commit, then push
Then:
  2. request reviewers on #177 and #966 (none yet)
  3. add #177/#966 to SRT-293's Pull requests                   → /release-scope sync
Waiting on: —
```

Lead with the single **next** step, then the rest in order, then what's waiting on others. Every
claim traces to command output; cite PR numbers, failing check names, `file:line` for threads.

## Step 4 — Hand off

Ask with `AskUserQuestion`: do the next step / pick another step / none. On a pick, run the matching
command (`/git-commit`, `/git-rebase`, `/pr-reply N`, `/pr-create`, `/release-scope …`). Pushing,
`gh pr ready` and requesting reviewers are outward actions — confirm the exact command first.

A quality-pass step edits code, which this command doesn't do: name the command to run with the
branch as its argument (`/pr-code-fix <branch>`, `/pr-code-cleanup`, `/pr-naming-cleanup`,
`/pr-test-cleanup`, `/pr-review`) and stop there. They resolve the branch, the worktrees and the PRs
the same way this command did, so don't warn that they may not find them.

## Rules

- Only this PR. Don't rank other work.
- Read-only until the user picks a step.
- Another session may be working on the same branch: if the working tree changes while you check,
  say so and re-check before acting.

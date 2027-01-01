---
description: Reply to reviewers' comments on your PR — one at a time, accept and fix or explain a rejection, acting only on your go-ahead.
allowed-tools: Bash(gh *), Bash(git *), Read, Write, Edit, Glob, Grep
argument-hint: "[pr-number|url] [comment id|url]"
---

## Context

- Current branch: !`git branch --show-current 2>/dev/null || echo "<not a git repo>"`
- Arguments: $ARGUMENTS

## Goal

Work through other people's review comments on **your** PR. (Posting *your* review of someone
else's PR is `/pr-review-post`.)

## Steps

1. **PR** = the argument, else the current branch's PR (`gh pr view -R <o/r> --json
   number,url,headRefName`). When cwd isn't a repo, resolve the repo, the branch and the PR with
   `~/.claude/docs/pr-workspace-resolution.md` — `gh` has no context at the workspace root.
   A comment id/URL narrows the run to that one comment.
2. **Collect open feedback:** unresolved review threads (graphql `reviewThreads { isResolved, comments }`)
   plus top-level comments (`gh pr view <N> -R <o/r> --comments`). Skip resolved threads, bots, and your own
   comments. Read the PR body and the code each comment points at.
3. **For each comment, one at a time:**
   - Show it (author, file:line, text).
   - Verdict: **accept** (it's right and actionable) or **reject** (wrong, out of scope, or already
     handled), with the reasoning grounded in the code.
   - Propose the change, or a short reply draft for a rejection.
   - Wait for the user's go-ahead before editing code or posting anything.
4. **Act on approval:** make the edit; reply in the thread (short, human, no AI boilerplate) — for a
   fix, say what changed; for a rejection, why. Never resolve threads unless the user asks.
5. **Finish:** when code changed, offer `/git-commit push`. List what was fixed, rejected, skipped.

## Rules

- Never post or push without an explicit go-ahead.
- No `Co-Authored-By` trailers.
- Add tests only when essential.

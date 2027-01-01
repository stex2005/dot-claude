---
description: Explain a PR (and its sibling-repo PRs) in a structured way — the problem, every behaviour change before vs after, what stays the same, interfaces and compatibility, how it's tested. Read-only.
allowed-tools: Bash(gh *), Bash(git *), Bash(ls *), Bash(for *), Bash(cd *), Bash(pwd *), Read, Glob, Grep
argument-hint: "[pr-number | url | branch]"
---

## Context

- Current directory: !`pwd`
- Current branch: !`git branch --show-current 2>/dev/null || echo "<not a git repo>"`
- Arguments: $ARGUMENTS — optional PR (number, URL or branch)

## What this does

Explains what a PR changes and what that means, for someone who hasn't read the code: a reviewer, an
operator, or you, a week later. It is not a review: it judges nothing and proposes no fixes (that is
`/pr-review`). Read-only: nothing is edited, commented on or pushed.

## Step 1 — Find the PR

In order, the first that applies:

1. The argument: a PR number (a bare number means the current repo), `repo#N`, a URL, or a branch.
2. The current branch's PR, if the branch isn't protected (`main`, `master`, `develop`,
   `release-candidate/*`, `feature/*` trunks).
3. The PR this conversation worked on, reviewed or merged. Name it.
4. Otherwise, ask which PR.

Siblings: every repo in the workspace with a PR from the same head branch, found with
`~/.claude/docs/pr-workspace-resolution.md` — which also gives the `-R <owner>/<repo>` every `gh`
call below needs, since the workspace root is not a repo — plus the PRs a cross-repo table in the
body names. Explain them together, as one change.

## Step 2 — Gather (cheaply)

Per PR:
- `gh pr view <n> -R <o/r> --json title,body,state,baseRefName,headRefName,commits,files,url`;
- `gh pr diff <n> -R <o/r>`;
- a linked issue or ticket named in the body (`gh issue view`, or the Jira/Confluence key), if any.

For each changed function, config key, param, message field or route, read the **base branch's**
version (`git show origin/<base>:<path>`, only the hunks' functions) so that "before" comes from code,
not from the description. Don't read whole files. No builds, no test runs, no sims.

## Step 3 — Explain

Write it in this order. Each section stays short; leave out a section that has nothing in it.

1. **In one sentence** — what changes and why.
2. **The problem** — what went wrong or was missing before, and the evidence (logs, a field
   container, a failing test, numbers from the body). Say when there is none.
3. **Behaviour changes** — a table, one row per observable change, traced to code on both sides:

   | When | Before (`<base>`) | After | Where |
   |---|---|---|---|
   | a Validate hit | `simplify_fine` row, 0.4 s budget | `simplify` reruns with `fine_time` 1.0 s | `steps.py:99` |

   Observable means what a robot, operator, log reader, caller or other repo can see: motion,
   planning results and times, defaults, params, messages and fields, logs and their wording, error
   tokens, routes, UI. Internal moves with no effect go under "Unchanged", not here.
4. **Unchanged** — what someone would expect to change but doesn't (the normal path, other phases,
   other robots, other repos), with the reason it is safe.
5. **Interfaces and compatibility** — params, config keys, message fields, service/API contracts and
   defaults added, removed or renamed, and whether old data, saved configs or other repos still
   work. Merge or deploy order, if the change spans repos.
6. **How it is tested** — the tests that cover each behaviour change (by name), and what is covered
   only by a sim run, a robot test, or nothing.
7. **Description vs code** — every claim in the PR body or commits the code doesn't bear out, or a
   behaviour change the body doesn't mention. "None" when they agree.

For a refactor or "no behaviour change" PR, section 3 becomes the proof: each output traced to its
producer on the base and on the head, old vs new in the table, and any difference called out.

## Rules

- Read-only.
- Every claim traces to code or command output: cite `file:line` (head unless marked base), the
  commit, or the PR body. Say "not verified" rather than guess.
- Plain words. Name the behaviour, not the diff ("a timeout now ends the try 0.6 s later"), and
  define a term the first time it is used.
- No findings, severities or fix proposals. If something looks wrong, put it in section 7 as a
  question.
- Leave out PR, ticket and session history that doesn't change what the code does.

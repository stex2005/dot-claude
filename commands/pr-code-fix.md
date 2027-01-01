---
description: Review a PR and fix what the review finds, one finding at a time — analyze each, propose a fix, change the code only on your go-ahead, then test and move on.
allowed-tools: Bash, Read, Edit, Write, Grep, Glob, AskUserQuestion
argument-hint: [pr-number|url|branch] [finding numbers]
---

## Goal

Review a PR and fix what the review finds, one finding at a time, like `/pr-code-cleanup`. Analyze each finding and propose a fix. Change code only on the user's go-ahead.

This is the whole review, not one axis of it: bugs, design, tests, operations, security and docs. When several findings are simplifications, test problems or naming, make them one finding that recommends `/pr-code-cleanup`, `/pr-test-cleanup` or `/pr-naming-cleanup` and keep them out of the loop.

## Scope

1. Resolve the branch, the checkout that holds it in each repo and that repo's PR by following `~/.claude/docs/pr-workspace-resolution.md`. Read it — it works from `~/ros_ws/src`, which is not a git repo, so a branch name, a PR number or a working directory is not something to ask for before those steps have run. The arguments (number, URL or branch) name the branch when given, else take the PR discussed earlier in this conversation. No PR yet: use the branch's diff against its base, uncommitted changes included. Never edit on `main`, `develop` or a release-candidate branch.
2. Work in that checkout, in every repo the findings touch.
3. When the arguments name finding numbers, take only those from the review and skip the rest.

## The review

1. Pull the PR with `gh pr view <pr> -R <o/r> --comments` and `gh pr diff <pr> -R <o/r>`, and the linked issue.
2. **Reuse instead of reviewing again** when a `/pr-review` ran earlier in this conversation and the PR's head commits haven't changed. Take its findings as they stand, with the severities and resolutions agreed in its `ask` triage.
3. Otherwise review the PR against the checklist in `~/.claude/commands/pr-review.md`: read that file and apply its Pre-Review Checklist and Code Review Checklist, its MUST / SHOULD / MAY severities and its rule on essential tests. The checklist has one source — don't keep a copy of it here.
4. Drop or reword findings that decisions made since the review have changed.
5. Don't print the review. Printing it is `/pr-review`, commenting it is `/pr-review-post`. Go straight to the plan.

## Budget

Stay cheap in tokens and time:
- Start from the diff. Read the functions it touches and what they lead to (`sed -n`/offsets), never whole large files.
- At most 8 findings in the loop, MUST first, then SHOULD, then MAY. List the rest in one line each, and never leave a MUST out of the loop.
- No subagents, and no full-suite runs. Per finding, run only the affected tests. Run all the tests covering the changed files once, at the end, before the summary.
- Start one private test master at the first run and reuse it. Stop it by its PID at the finish.
- Keep proposals to the template. Show the new code only when it's short or when words can't describe it.

## Plan

List the findings as numbered rows: severity, `file:line`, the problem in one line, the fix in one line, and whether it's in the PR's diff or outside it. Order them MUST, then SHOULD, then MAY, and put a fix that another one builds on first. When several findings come from one cause, make them one finding that fixes the cause.

If the PR is clean, say that and stop. Don't invent findings.

Show the list once, then go straight into the first finding.

## One finding at a time

1. **Analyze.** Read the code around the finding and follow it to where it matters. Check that it still holds, when it can happen and what the effect is. Don't edit anything yet. If the finding is wrong or narrower than the review said, say so in the proposal, even if its severity or resolution was already agreed.
2. **Propose and stop.** Show the analysis and the smallest fix that resolves the finding, then wait:

   ```
   [2/7] SHOULD · world_scanner.py:2443 · in diff
   Analysis: <does it hold, when it happens, what it does, in two or three sentences>
   Proposed fix: <the change, naming the function or line>
   Test: <the existing tests to run; a new test only if essential, with why>
   Alternatives: <only if one behaves differently>
   Recommendation: fix now, follow-up or drop
   ```

3. **Fix, on a go-ahead only.** Stay inside the finding: no drive-by cleanups, even in the same function.
4. **Test.** Only essential tests go into the PR: a new test is for new core logic or a regression the existing tests can't catch, never for coverage of pass-through wiring. When one is essential, say why in the proposal, write it first and watch it fail. Tests for development or diagnosis are allowed, but write them in the scratchpad, not in the repo, and never leave them in the working tree. Adapting an existing test or stub to the change is fine. Run the narrowest existing tests that cover the change, plus the repo's linter on changed files. Follow the repo's rules on what is safe to run. For ROS repos that means a private master on a port you checked is free (`ss -ltn`, and outside any `/pr-sim` session's range), stopped by the PID you started, never by `pkill` on a pattern. Comments, constants and other changes with no behaviour effect need only the linter.
5. **Report, then propose the next.** Give the result in a few lines, and put the next finding's proposal in the same message, so each finding costs one stop:

   ```
   [2/7] SHOULD · world_scanner.py:2443 · fixed
   <what changed, one or two sentences>
   Tests: <command> → <result>, or what could not be run
   ```

If the tests fail and the cause isn't the fix, stop and ask.

A finding that only asks for a test is recommended as `skip` unless the test is essential by the rule above.

A finding that isn't a code change, such as opening a PR, merge order or confirming something with another team, is listed as `needs you`. Don't act on it, and move on to the next proposal in the same turn.

**Exception: a finding only the user can decide** (is a value right for the hardware, is a behaviour change acceptable, merge or revert). Ask it straight away with `AskUserQuestion`, one finding per call, before the next proposal. Don't leave it as `needs you` or bury it in a proposal or in the closing question. The question stands on its own: the fact found, what it changes on the robot or for the user, and the decision needed. Each option says what you'll do if it's picked. A "fix" or "go" on another finding doesn't answer it.

## Loop

After each proposal, the user may say:

- **"go"**, **"fix"** or **"fix it"**: apply the proposed fix.
- **Feedback** ("simpler", "use a constant"): revise the proposal and show it again. Don't edit yet. Feedback is not a go-ahead. If a go-ahead comes with a new idea ("fix it, or maybe an enum?"), revise and confirm.
- **"next"** or **"skip"**: leave the finding unfixed and propose the next one.
- **"follow-up"**: leave it, record it for a follow-up issue, and propose the next one.
- **"revert"**: undo only the last fix. Never `git checkout`/`git restore` a whole file that holds earlier fixes or other uncommitted work.
- **"rest"** or **"all"**: apply the remaining proposals without stopping for each. Stop only for failing tests or a fix with real alternatives.

## Finish

Never commit or push unless asked. Fixes stay in the working tree, so the user can review them together; `/git-commit` is the usual next step.

End with:
- a table of every finding and its outcome (fixed, skipped, follow-up, needs you);
- the tests the fixes added to the PR and why each is essential, and what wasn't tested;
- findings left out of the loop by the budget, and the ones handed to `/pr-code-cleanup`, `/pr-test-cleanup` or `/pr-naming-cleanup`;
- follow-ups (outside scope, needs another repo, needs the user);
- anything a fix changed that the PR description or an existing comment still claims.

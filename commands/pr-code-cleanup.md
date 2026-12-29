---
description: Simplify, restructure, shorten and clean up the production code around a PR — duplication, dead code, needless layers or state, overlong functions, noisy comments — with behaviour unchanged; one finding at a time like /pr-test-cleanup, edits on your go-ahead. Use instead of /simplify.
allowed-tools: Bash, Read, Edit, Write, Grep, Glob
argument-hint: [pr-number|url|branch] [path...]
---

## Goal

Make the PR's code smaller and easier to read without changing what it does: less code, fewer concepts, one place per rule. A cleanup that adds more than it removes needs a clear gain in readability. Go through the findings one at a time, like `/pr-test-cleanup`, and change code only on the user's go-ahead.

This isn't a bug hunt. If you find a bug or a behaviour that looks wrong, don't fix it here: list it in the summary for `/pr-review` and `/pr-code-fix`. Tests belong to `/pr-test-cleanup`, names to `/pr-naming-cleanup`.

## Scope

1. Resolve the branch, the checkout that holds it in each repo and that repo's PR by following `~/.claude/docs/pr-workspace-resolution.md`. Read it — it works from `~/ros_ws/src`, which is not a git repo, so a branch name, a PR number or a working directory is not something to ask for before those steps have run. The arguments (number, URL or branch) name the branch when given, else take the PR discussed earlier in this conversation. No PR yet: use the branch's diff against its base, uncommitted changes included. Never edit on `main`, `develop` or a release-candidate branch.
2. Collect the code in scope:
   - the production code the diff adds or changes (`git diff <base>...HEAD`, without tests, generated files and lock files), and the whole functions around those lines;
   - its direct callers and callees, when the cleanup needs them;
   - existing helpers that already do what the new code does: grep the repo, and the shared repos it imports from, for the same operation, constant or message;
   - extra paths named in the arguments.
3. Stop at that boundary. Older code is in scope only when the PR duplicates it, makes it dead or has to change with it. Anything else goes in the summary as a follow-up.

## Budget

Stay cheap in tokens and time:
- Start from the diff. Read only the functions it touches and what they lead to (`sed -n`/offsets), never whole large files.
- At most 8 findings per run, the ones that remove the most code or concepts first. List the rest as follow-ups in one line each.
- No subagents, and no full-suite runs. Per finding, run only the affected tests. Run all the tests covering the changed files once, at the end, before the summary.
- Start one private test master at the first run and reuse it. Stop it by its PID at the finish.
- Keep proposals to the template. Show the new code only when it's short or when words can't describe it.

## What to look for

| Problem | Looks like | Usual fix |
|---|---|---|
| **Duplicate** | the same rule, formula or constant in two places; pickup/dropoff or left/right twins; a helper that already exists in this repo or a shared one | keep one, call it from both; a value is read from its source, not mirrored |
| **Dead** | unused functions, parameters, imports, flags or fields; branches no caller can reach; commented-out code; leftovers of an approach the PR dropped | delete |
| **Needless layer** | a wrapper that only forwards, a class with one method, a parameter with one value, options nobody asked for | inline it, drop the option |
| **Needless state** | a field that can be computed, a value cached or passed along and read once, flags that must stay in step | derive it where it's used |
| **Defensive noise** | checks for what the caller or type already guarantees, a broad `except` that hides errors, fallbacks that can't happen | delete, or check once at the boundary |
| **Tangled** | deep nesting, long functions doing several things, boolean flags that switch behaviour, long parameter lists passed through | early returns, split by step, pass the object that already holds the values |
| **Misplaced** | logic in a node or a caller that belongs to the manager or helper owning the data | move it to the owner |
| **Unclear** | names that don't say what the value is, missing units, magic numbers, comments that repeat the code, long docstrings, stale comments | rename, name the constant, trim to the why |

Keep, and don't flag:
- code that is longer because it's clearer. Fewer lines isn't the goal by itself;
- repetition that isn't the same rule: two places that look alike but change for different reasons;
- names and shapes other repos, the debugger, saved files or the robot depend on (message and service fields, param names, log text that is searched, pickled fields), unless the user agrees to change every user of them;
- checks and fallbacks that protect the robot or people, even when they look redundant;
- style the linter already decides.

## Behaviour stays the same

Before proposing a finding, say why the result is the same: same outputs, side effects, errors, logs others rely on, order of calls, locking and speed in hot loops. Grep for every caller of what you change or delete, in the sibling repos too, including string lookups (`getattr`, launch files, params, `patch` targets).

If the behaviour would change, even for the better, say so in the proposal and recommend `follow-up`. If no test covers the code, say so: propose only changes you can prove by reading, or check old against new with a throwaway script in the scratchpad.

## Plan

List the findings as numbered rows: problem, `file:line`, one-line change, estimated lines saved, and whether it's in the PR's diff or outside it. Order them so a deletion comes before a restructure of the same code. When several findings come from one cause, such as a rule living in the wrong place, make them one finding that fixes the cause.

If the code is already clean, say that and stop. Don't invent findings.

Show the list once, then go straight into the first finding.

## One finding at a time

1. **Analyze.** Read the code, its callers and its history when the reason isn't obvious (`git log -L` or `git blame`). Check that the finding holds. Don't edit anything yet. If it's narrower than it looked, say so.
2. **Propose and stop.** Show the analysis and the smallest change, then wait:

   ```
   [2/5] duplicate · managers/sku_handler.py:255 · in diff
   Code: <function or class>
   Analysis: <what it does now and why that is more than it needs, in two or three sentences>
   Proposed change: <delete, merge into X, inline, move to Y, rename>
   Same behaviour because: <the reason, and the callers checked>
   Covered by: <tests to run, or "no test: checked by …">
   Size: <-N/+M lines>
   Recommendation: apply, skip or follow-up
   ```

3. **Apply, on a go-ahead only.** Stay inside the finding: no drive-by cleanups, even in the same function.
4. **Test.** Run the narrowest tests that cover the change and the repo's linter on the changed files. Follow the repo's rules on what is safe to run. For ROS repos that means a private master on a port you checked is free (`ss -ltn`, and outside any `/pr-sim` session's range), stopped by the PID you started, never by `pkill` on a pattern. A test that only breaks because it patches a moved or renamed name may be adapted. If a test fails on behaviour, the cleanup is wrong: undo it and say so.
5. **Report, then propose the next.** Give the result in a few lines, and put the next finding's proposal in the same message, so each finding costs one stop:

   ```
   [2/5] duplicate · managers/sku_handler.py:255 · applied
   <what changed, one or two sentences> (-N/+M lines)
   Tests: <command> → <result>
   ```

## Loop

After each proposal, the user may say:

- **"go"**, **"fix"** or **"apply"**: apply the proposed change.
- **Feedback** ("inline it instead", "keep that name"): revise the proposal and show it again. Don't edit yet. Feedback is not a go-ahead.
- **"next"** or **"skip"**: leave the code as it is and propose the next one.
- **"follow-up"**: leave it, record it for the summary, and propose the next one.
- **"revert"**: undo only the last change. Never `git checkout`/`git restore` a whole file that holds other uncommitted work.
- **"rest"** or **"all"**: apply the remaining proposals without stopping for each. Stop only for failing tests, a behaviour change or a change with real alternatives.

## Finish

Never commit or push unless asked. `/git-commit` is the usual next step.

End with:
- a table of every finding and its outcome (applied, skipped, follow-up);
- before → after line count for each touched file;
- the tests run and their result, and any changed code no test covers;
- possible bugs found on the way, for `/pr-review`;
- follow-ups (outside scope, changes behaviour, needs another repo);
- anything a PR description, comment or doc still claims that's no longer true.

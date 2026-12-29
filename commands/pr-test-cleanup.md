---
description: Trim and restructure the tests around a PR — circular, over-mocked, implementation-pinned, duplicate or non-essential tests — including relevant tests the PR doesn't touch; one finding at a time like /pr-code-fix, edits on your go-ahead.
allowed-tools: Bash, Read, Edit, Write, Grep, Glob
argument-hint: [pr-number|url|branch] [path...]
---

## Goal

Keep the test suite lean, always: small, modular and in scope, one test per behaviour, each checking an outcome, nothing spurious. When in doubt, fewer tests. Work on the tests around a PR, the ones it touches and the ones that cover the code it changes, even when the PR itself doesn't touch them. Go through the findings one at a time, like `/pr-code-fix`, and change tests only on the user's go-ahead.

Production code belongs to `/pr-code-cleanup`, names to `/pr-naming-cleanup`.

## Scope

1. Resolve the branch, the checkout that holds it in each repo and that repo's PR by following `~/.claude/docs/pr-workspace-resolution.md`. Read it — it works from `~/ros_ws/src`, which is not a git repo, so a branch name, a PR number or a working directory is not something to ask for before those steps have run. The arguments (number, URL or branch) name the branch when given, else take the PR discussed earlier in this conversation. No PR yet: use the branch's diff against its base, uncommitted changes included. Never edit on `main`, `develop` or a release-candidate branch.
2. Collect the tests in scope:
   - every test file the PR's diff touches;
   - tests that exercise the production code the PR changes: grep `tests/` for the changed modules, classes, functions and constants (imports, `monkeypatch`/`patch` targets, fixture use);
   - extra paths named in the arguments.
3. Stop at that boundary. Don't sweep the whole suite. A bigger problem found just outside it, such as a file-wide pattern, goes in the summary as a follow-up.

## Budget

Stay cheap in tokens and time:
- Find tests by grep, not by reading. Read only the test functions and fixtures that hit the changed symbols (`sed -n`/offsets), never whole test files or the whole module under test.
- At most 8 findings per run. When there are more, keep the ones that remove the most duplication or pinning, and list the rest as follow-ups in one line each.
- No subagents, and no full-suite runs. Per finding, run only the affected tests (node ids or `-k`). Run all the in-scope files once, at the end, before the summary.
- Start one private test master at the first run and reuse it. Stop it by its PID at the finish.
- Keep proposals to the template. Don't paste test bodies back; name them by `file:line`.

## What to look for

For each test in scope, read it and the code it exercises. Then classify it:

| Problem | Looks like | Usual fix |
|---|---|---|
| **Circular** | asserts a function's output equals the constant it was built from; a mock returns X and the test asserts X; expected values computed the same way as the code | delete the assert, or check a property the code must guarantee |
| **Over-mocked** | most collaborators patched, asserts on `call_args`/`call_count` of internals or private helpers; the test would pass with the real logic deleted | test through the public entry point with only the boundary faked (ROS services, hardware, network); else delete |
| **Pinned to the implementation** | hardcodes a table, order, count, exact log/message string or private name that lives in production data or config | derive the expected value from the source (`len(TABLE)`, a key) or assert only the behaviour (it plans, it fails, it stops) |
| **Duplicate** | same path as another test with different data; pickup/dropoff or A/B twins | merge into one `pytest.mark.parametrize` test |
| **Non-essential** | pass-through wiring, framework/stdlib behaviour, dev/debug scaffolding, coverage for its own sake | delete |
| **Misplaced / not modular** | the test lives in another module's file; a fixture is copied across files; one test checks several unrelated behaviours | move it; share the fixture in the nearest `conftest.py`; split it |

Keep, and don't flag:
- the only test of a behaviour, and regression tests that still fail without their fix;
- tests that exercise a contract with another repo or the debugger (message fields, param names, schema keys), even when they look like wiring.

Before you recommend a delete or a merge, name the test that still covers that behaviour. If none does, the test stays (rewrite it if it's pinned or over-mocked).

## Plan

List the findings as numbered rows, one per test or assert, grouped per test file (or per behaviour when one spans files). Mark each row as in the PR's diff or outside it, so the user can see what's beyond the PR. Rows with no finding aren't listed, but say in one line per file which tests you kept and why. Don't touch production code. When a test can only be fixed by changing production code, such as adding a seam, list it as a follow-up.

Show the list once, then go straight into the first finding.

## One finding at a time

1. **Analyze.** Read the test and the code it exercises. Check that the finding holds: what the test really proves, and which other test covers the same behaviour. Don't edit anything yet. If the finding is narrower than it looked, say so.
2. **Propose and stop.** Show the analysis and the smallest change, then wait:

   ```
   [2/5] duplicate · tests/test_path_planners_ert.py:1062 · in diff
   Test: test_dropoff_ert_calls_in_order_until_one_plans
   Analysis: <what it proves, why that is circular / over-mocked / pinned / duplicate / non-essential, in two or three sentences>
   Proposed change: <delete, merge into X, rewrite to assert Y, move to Z>
   Still covered by: <test(s) that keep the behaviour, or "— (rewrite, not delete)">
   Recommendation: apply, skip or follow-up
   ```

3. **Apply, on a go-ahead only.** Stay inside the finding: no drive-by cleanups, even in the same file.
4. **Test.** Run the narrowest tests that cover the change and the repo's linter on the changed files. Follow the repo's rules on what is safe to run. For ROS repos that means a private master on a port you checked is free (`ss -ltn`, and outside any `/pr-sim` session's range), stopped by the PID you started, never by `pkill` on a pattern. If a test fails and the cause isn't the cleanup, stop and ask. If the change leaves a production branch untested, revert it and say so.
5. **Report, then propose the next.** Give the result in a few lines, and put the next finding's proposal in the same message, so each finding costs one stop:

   ```
   [2/5] duplicate · tests/test_path_planners_ert.py:1062 · applied
   <what changed, one or two sentences>
   Tests: <command> → <result>
   ```

## Loop

After each proposal, the user may say:

- **"go"**, **"fix"** or **"apply"**: apply the proposed change.
- **Feedback** ("merge instead", "keep that assert"): revise the proposal and show it again. Don't edit yet. Feedback is not a go-ahead.
- **"next"** or **"skip"**: leave the test as it is and propose the next one.
- **"follow-up"**: leave it, record it for the summary, and propose the next one.
- **"revert"**: undo only the last change. Never `git checkout`/`git restore` a whole file that holds other uncommitted work.
- **"rest"** or **"all"**: apply the remaining proposals without stopping for each. Stop only for failing tests or a change with real alternatives.

## Finish

Never commit or push unless asked. `/git-commit` is the usual next step.

End with:
- a table of every finding and its outcome (applied, skipped, follow-up);
- before → after test count and line count for each touched file;
- the behaviours that lost a test, which should be none, or each one with the reason;
- follow-ups (outside scope, needs a production change);
- anything a PR description or review comment still claims about the tests that's no longer true.

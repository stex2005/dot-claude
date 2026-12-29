---
description: Check that the names a PR adds or changes match the conventions already used in their module and across the codebase (one term per concept, same patterns, units, prefixes, log tags, test names); one finding at a time like /pr-code-cleanup, renames on your go-ahead, asks when the codebase itself is split.
allowed-tools: Bash, Read, Edit, Write, Grep, Glob, AskUserQuestion
argument-hint: [pr-number|url|branch] [path...]
---

## Goal

One concept, one name, everywhere. A PR should speak the codebase's language, not fork it: no new synonym for a term that already exists, no second pattern next to the established one, no "better" name that only this PR uses. Consistency wins over taste. When the codebase is itself split between two names, or a rename would reach past the PR, **ask the user** which one wins; never pick silently.

Go through the findings one at a time, like `/pr-code-cleanup` and `/pr-test-cleanup`, and rename only on the user's go-ahead.

This isn't a bug hunt or a code cleanup. A bug goes to `/pr-review` and `/pr-code-fix`, a simplification to `/pr-code-cleanup`, a test problem to `/pr-test-cleanup`; list them in the summary.

## Scope

1. Resolve the branch, the checkout that holds it in each repo and that repo's PR by following `~/.claude/docs/pr-workspace-resolution.md`. Read it — it works from `~/ros_ws/src`, which is not a git repo, so a branch name, a PR number or a working directory is not something to ask for before those steps have run. The arguments (number, URL or branch) name the branch when given, else take the PR discussed earlier in this conversation. No PR yet: use the branch's diff against its base, uncommitted changes included. Never edit on `main`, `develop` or a release-candidate branch.
2. Collect the names in scope, from `git diff <base>...HEAD` (production code and tests, not generated or lock files):
   - identifiers the diff adds or renames: modules, files, classes, functions, methods, parameters, variables, constants, fields, enum values;
   - strings that act as names: ROS params and topics, config keys, message and service fields, log tags and searchable log text, error tokens, debugger/API keys, test names and parametrize ids;
   - words in new comments and docstrings that name a concept (a comment calling `floor_z` "the grasp height" forks the term too);
   - extra paths named in the arguments.
3. Stop at that boundary. Older names are in scope only when the PR copies, half-renames or contradicts them. Anything else goes in the summary as a follow-up.

## Budget

- Start from the diff. Grep for each name and its concept; read only the hits you need (`sed -n`), never whole large files.
- At most 8 findings per run, the ones that fork a concept first. List the rest as follow-ups in one line each.
- No subagents, no full-suite runs. Per finding, run only the affected tests. Run all the tests covering the changed files once, at the end. Start one private test master at the first run, reuse it, stop it by its PID at the finish.

## How to find the convention

For each name, establish what the codebase already calls the same thing, nearest first:

1. **The same function and class** — a local variable named differently from the parameter it holds, a sibling helper's pattern.
2. **The same module** — how its other functions, constants, log lines and tests name this concept.
3. **The same repo** — `git grep -n` for the concept, its synonyms and the pattern (`_m`/`_s`/`_rad` suffixes, `is_`/`has_` booleans, `_cb` callbacks, `[TAG]` log prefixes, `test_<behaviour>` style).
4. **The shared repos it imports from, and the repos that read it** (common, msgs, debugger, PO) — a param or field name is a contract.

Count the uses: the convention is what the code mostly does, not what one file does. Say where it comes from (`file:line`, and how many hits for each variant).

## What to look for

| Problem | Looks like | Usual fix |
|---|---|---|
| **Fork** | a new term for an existing concept (`reached_height` next to `floor_z`, `pad` next to `padding_m`) | use the existing term |
| **Split pattern** | a second naming pattern beside the established one (`get_x` vs `x()`, `box_ceiling_margin_m` vs `ceiling_margin`, `test_it_does_x` vs `test_x`) | follow the established pattern |
| **Missing unit or sign** | a length, time or angle without the codebase's unit suffix; an offset whose sign isn't clear | add the suffix the module uses |
| **Half rename** | the PR renames a thing but leaves old names in comments, logs, docstrings, tests or other repos | finish the rename, or keep the old name |
| **Misleading** | the name says something the value isn't (a "floor" that can go down, a `_m` that is mm, a boolean named like a count) | rename to what it is, using existing vocabulary |
| **Wrong scope** | a public-looking name for a private helper, or the reverse; a module-level constant named like a local | match the module's visibility convention |
| **Log and token drift** | a log tag, error token or searchable phrase that differs from the module's (`[WP]` vs `[Waypoint]`) | keep the existing tag and wording |

Keep, and don't flag:
- names the linter already decides (case style);
- a name that is longer because it's clearer, when it still uses the codebase's words;
- two names for things that really are different, even if they look alike. Say why they differ;
- names other repos, the debugger, saved files, dashboards or the robot depend on (message and service fields, param names, pickled fields, searched log text), unless the user agrees to change every user of them. Then the finding lists every user.

## When to ask

Ask the user with `AskUserQuestion` (each question standing on its own: the names, the counts, the files) when:
- the codebase uses two conventions for the same thing in comparable amounts, so there is no single answer;
- the consistent name would need a rename outside the PR, or in another repo;
- the existing name is itself misleading, and consistency would spread it.

Options: the established name (with its count), the alternative, and "keep as is". Record the answer as the convention for the rest of the run.

## Plan

List the findings as numbered rows: problem, `file:line`, current name → proposed name, the convention's evidence (`file:line`, hit counts), and whether it's in the PR's diff or outside it. Group renames of one concept into one finding. If the names already match, say that and stop. Don't invent findings.

Show the list once, then go straight into the first finding.

## One finding at a time

1. **Analyze.** Grep every use of the name and its concept, in sibling repos too, including string lookups (`getattr`, `patch` targets, launch files, params, YAML, debugger JS, log queries). Check that the finding holds.
2. **Propose and stop.**

   ```
   [2/5] fork · managers/waypoint_manager.py:1311 · in diff
   Name: reached_z → floor_z
   Convention: floor_z — 14 uses in waypoint_manager.py, 6 in tests; reached_z only here
   Users: <every place the name appears, or "local to the function">
   Proposed change: <rename, in which files>
   Same behaviour because: <no string lookups / every user changes together>
   Covered by: <tests to run>
   Recommendation: apply, skip, follow-up or ask
   ```

3. **Apply, on a go-ahead only.** Rename every use in the finding's scope, comments and tests included, so nothing is half-renamed. No drive-by renames.
4. **Test.** The narrowest tests that cover the change plus the repo's linter on the changed files; for ROS repos a private master on a port you checked is free (`ss -ltn`, outside any `/pr-sim` session's range), stopped by the PID you started. Grep once more that the old name is gone where it should be.
5. **Report, then propose the next**, in the same message:

   ```
   [2/5] fork · managers/waypoint_manager.py:1311 · applied
   <what was renamed, where>
   Tests: <command> → <result>
   ```

## Loop

- **"go"**, **"fix"** or **"apply"**: apply the proposed rename.
- **Feedback** ("keep the old name", "use X instead"): revise and show again. Feedback is not a go-ahead.
- **"next"** or **"skip"**: leave it, propose the next one.
- **"follow-up"**: leave it, record it for the summary.
- **"revert"**: undo only the last rename. Never `git checkout`/`git restore` a whole file that holds other uncommitted work.
- **"rest"** or **"all"**: apply the remaining proposals without stopping, except for failing tests, a rename that reaches past the PR, or one that needs a decision (ask).

## Finish

Never commit or push unless asked. `/git-commit` is the usual next step.

End with:
- a table of every finding and its outcome (applied, skipped, follow-up, decided by the user);
- the conventions the user decided, so they can be reused (offer to save one as a feedback memory when it's general);
- the tests run and their result;
- follow-ups: names outside the PR that fork the same concept, renames that need another repo;
- anything a PR description, comment or doc still calls by an old name.

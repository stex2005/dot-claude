---
description: Curate the regression scene suite in ~/Data/scenes — add a critical scene (from a field container, a debugger upload or a session), trim the boxes picked before it, name it, record what it checks; also load/list/check/index.
allowed-tools: Bash(~/.claude/scripts/scene_suite.sh *), Bash(~/.claude/scripts/pr_session.sh *), Bash(ducklab *), Bash(zcat *), Bash(jq *), Bash(ls *), Bash(find *), Bash(date *), Read
argument-hint: "add <scene.pkl|container|scan> [box N] [notes] | load <case> [session] | rename <case> <new> | list | check | index"
---

## Context

- Arguments: $ARGUMENTS
- Suite: !`~/.claude/scripts/scene_suite.sh list 2>/dev/null || echo "(empty)"`
- Sessions: !`~/.claude/scripts/pr_session.sh list 2>/dev/null || true`

## What the suite is

The scenes that broke the planners in the field or in CI, one case each, so a regression suite grows
over time (and later goes to S3). `~/Data/scenes/` (override with `SCENE_SUITE`) is flat:

- `<case>.pkl`: the scene, trimmed to what the case needs; box ids unchanged;
- `<case>.json`: what the case checks and where it came from;
- `originals/<case>.pkl`: the untrimmed source, so a trim can be redone;
- `README.md`: the index, generated.

Case name: `<flag>_<shelf>_<column>_<size>_<code>`, the naming of the real-box e2e set in S3
(`unloading_robot_task_executor/tests/end_to_end/`, `tests/_extract_real_boxes.py` `categorize`) plus
the scan's code so names stay unique: `regular_bottom_left_narrow_cmwsc`. Lowercase, `_` only, no
dashes. `flag` is regular, closeup or autorecovery (multipick for a multipick case); `shelf`, `column`
and `size` come from the target box (`scene_suite.sh name` works them out); `code` is the scan's code
(`cmwsc`), or one short word for a scene with none (`e2e`, `highrec`). Phase, symptom, robot and date
go in the json, not the name. The set is meant for
`s3://contoro-unloading-robot/unloading_robot_task_executor/tests/regression_scenes/`.

All mechanics live in `~/.claude/scripts/scene_suite.sh` (installed by dot-claude's `install.sh`).
This command works out the arguments and the metadata.

## Steps

1. **Subcommands.** `list`, `check`, `index`: run `scene_suite.sh <verb>` and report. `rename <case>
   <new>`: check the new name with the user first. `load <case>`:
   needs a running session (`--session`, see step 3); run `scene_suite.sh load <case> --session <name>`
   and give the debugger URL.

2. **`add`: find the source scene.**
   - A `.pkl` path: use it. A bare name: look in the debugger uploads (`~/ros_ws/src/unloading_robot_debugger/uploads/`),
     `~/ros_ws/log/pickup_sequence_generator/`, `~/ros_overlays/scenes/*/` and `~/Data/duck*/containers/*/scans/*/`.
     Several different files of that name (compare sizes and shas, skip `.local/` copies): list them and ask.
   - A field container (id, name or URL) and a box: pull its scans and logs if not already in
     `~/Data/<duck>/containers/<date>/<name>/` (`yes | ducklab [--profile staging] pull <id> --data scans,logs`;
     a container whose manifest names `staging.admin.contoro.com` needs `--profile staging`). Find the
     case's `[PLAN] <Phase> Box <N>` lines in `logs/task-executor.jsonl.gz`, then the scene: the last
     `save_pkl_scene wrote …_<yyyymmdd>_<hhmmss>.pkl` before them, matched to the scan pkl whose epoch
     suffix is that time (`date -u -d @<epoch>`).

3. **`add`: what to trim.** For a field scene, the boxes picked from that scan before the case
   (`[PLAN] Pickup Box <id> Succeeded` between the save and the case) were gone on the robot: remove
   them. Other boxes go only when the user names them. Not knowing what was picked (an upload with no
   container) means no trim; say so in `notes`. Trimming needs a running `/pr-sim` session's debugger:
   use one this conversation started, or start `scenes` on the base the user works on
   (`pr_session.sh setup scenes --base <base> && pr_session.sh up scenes`). Never trim through another
   session's debugger.

4. **`add`: name and metadata.** Get the case name from the target box:
   `scene_suite.sh name <src.pkl> <box> <code> --session <name> [--closeup|--multipick]` (`--multipick` for a multipick case, `--closeup` when the
   scene is a close-up scan). Then, from the logs or what the user and the project notes say, the fields:

   | Field | Content |
   |---|---|
   | `phase`, `boxes`, `grasp` | the case: phase, target box id(s), grasp key if the case needs one |
   | `symptom` | what failed, with the log's words (`BLEND_FAILED`, fallback numbers, the colliding pair) |
   | `expect` | what a fixed build does, checkable ("dropoff succeeds via hybrid-ert or hybrid-rrt, not hybrid-pilz") |
   | `robot`, `container`, `scan_id`, `sw`, `recorded` | where it came from (field scenes) |
   | `log` | the key log line(s), with time |
   | `notes` | why boxes were removed or not, related PRs and issues |

   Show the name and the fields, and wait for the user's OK before adding. Then run:
   ```bash
   ~/.claude/scripts/scene_suite.sh add <src.pkl> <case> [--remove ID,ID --session <name>] --set key=value ...
   ```
   The script refuses a name that doesn't fit the pattern, an existing case (unless `--force`), and a
   trim that would change any kept box's id.

5. **Check it loads.** `scene_suite.sh load <case> --session <name>`, then `GET /api/scene/<case>.pkl`
   on that debugger: the target box(es) are there and the box count is the source's minus the removed
   ones. Remove the copy from the session's `uploads/` (and `uploads/.local/`) afterwards.

6. **Report**: the case name, the boxes removed, the README row, and `scene_suite.sh check`'s result.

## Rules

- Box ids are identity: never renumber or reassign them; trims go through the debugger only.
- Never edit or delete `originals/`; re-trim from it with `add <originals/<case>.pkl> <case> --force`.
- Edit a case's metadata in its json, then `scene_suite.sh index`; never hand-edit `README.md`.
- A suite entry without a target box and an `expect` is not a case: ask for them.
- S3 upload is not set up yet: say so if asked, don't improvise one.

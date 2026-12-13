---
description: Generate the Confluence release notes for a release line — "vX.Y Release Notes" (operator summary, kept current through hotfixes) plus one child page per version ("vX.Y.0 Release Notes" with change log and sample config; "vX.Y.Z Release Notes <date>" per patch) — aggregated across all product repos, with placeholders for the human-written Recommendations and Test/Validation sections.
allowed-tools: Bash(git *), Bash(gh *), Bash(duckctl *), Bash(cd *), Bash(ls *), Bash(for *), Bash(grep *), Bash(cat *), Bash(find *), Bash(pwd *), Bash(test *), Bash(echo *), Read, Glob
argument-hint: "[version] [sync|update] [--jira | --confluence]"
---

## Context

- Current directory: !`pwd`
- Repos dir env: !`printenv CONTORO_REPOS_DIR || echo "<unset>"`
- Current software version: !`duckctl sw version 2>/dev/null || echo "<duckctl unavailable>"`
- gh on PATH: !`command -v gh >/dev/null 2>&1 && gh --version | head -1 || echo "<gh missing>"`
- Arguments: $ARGUMENTS — optional `[version]` (e.g. `v3.2.0`; defaults to the current RC), optional op `sync` (alias `update`), optional target `--jira` / `--confluence` (default both).

## What this does

Writes a release line's notes as **a summary page plus one child page per version**, modelled on
v3.4 (<https://contoro.atlassian.net/wiki/spaces/Software1/pages/1597669385>, the release owner's edit):

| Page | Audience | Holds |
|---|---|---|
| **`vX.Y Release Notes`** (parent) | operators | how to upgrade, high-level new features, recommendations, test results, technical changes, a **Release History** row per version. Short, **kept current through every hotfix** — it describes the line, not one cut. |
| **`vX.Y.0 Release Notes`** (child) | engineers | the minor in the **patch-page layout**: Critical Instructions, Upgrade Instructions, New Features with PR links, Test results, Silent / Critical Changes, **Detailed Changes** — then the page change log and **Sample Configuration**. Example: [v4.0.0](https://contoro.atlassian.net/wiki/spaces/Software1/pages/1655406605). |
| **`vX.Y.Z Release Notes <Mon D, YYYY>`** (child, one per patch) | engineers + field | one patch: what it fixes and why, upgrade steps, test results, silent/critical changes, Detailed Changes. Example: [v3.4.1](https://contoro.atlassian.net/wiki/spaces/Software1/pages/1611595847). |

- **A patch is split across two pages.** Its headline (bold line + one sentence, ticket, link) goes on the summary page (Other Features + Release History); mechanism, test evidence, silent changes and PRs go on its `vX.Y.Z` page. Never paste the patch page's explanation into the summary.
- **The operator page is a summary, not a changelog** — what an operator will see, use or must do, in their words. PR numbers, mechanisms, refactors, CI go on the version pages; when in doubt, there.
- The v3.3 page (<https://contoro.atlassian.net/wiki/spaces/Software1/pages/1416167594>) is the old mixed single-page shape — copy its tone, not its layout.

**Templates are the source of truth for page shape** (under *Robot Release History*, Software1). Read them as `contentFormat: html` before writing and build each page from its template: same sections, order, panel types, icons, colours, fixed sentences, table headers. Drop the top `panel-note` ("Template. Copy everything below…") and replace every `<placeholder>`. Where a template and the rules below disagree, the template wins.

| Page | Template |
|---|---|
| `vX.Y Release Notes` | [vX.Y Release Notes [Template]](https://contoro.atlassian.net/wiki/spaces/Software1/pages/285212870) — id `285212870` |
| `vX.Y.0 Release Notes` | [vX.Y.0 Release Notes [Template]](https://contoro.atlassian.net/wiki/spaces/Software1/pages/1622048816) — id `1622048816` |
| `vX.Y.Z Release Notes <date>` | [vX.Y.Z Release Notes [Template]](https://contoro.atlassian.net/wiki/spaces/Software1/pages/1622048826) — id `1622048826` |

Template missing (CQL `ancestor = 252870750 AND title ~ "Template"`) → fall back to the rules below and say so.

It aggregates every merged PR across all product repos from the previous release line up to the `release-candidate/vX.Y.Z` branches, then **fully writes** the pages, leaving Recommendations for Operators and Test and Validation Results to a human. Read-only until the **confirmed** page writes. New pages are created as **drafts**; existing pages keep their status.

## Modes

| Invocation | Does |
|---|---|
| `/release-notes [version]` | **Create** — gather, synthesize, create the draft pages (Steps 0–3) |
| `/release-notes [version] sync` (or `update`) | **Sync** — re-gather, refresh the pages in place plus the Jira side (Step 4). Run after every hotfix. |

If the user hands you a page URL, or `vX.Y Release Notes` already exists (often a copy of the previous release's page), that page is the target: run **sync** against it, never create a second one.

`sync` target flag (like `/release-scope`), default **both**: `--confluence` = the release-notes pages only; `--jira` = only link the release's merged PRs into the SRT feature tickets.

One preview covers every pending write (Jira and Confluence); one OK applies it. A "go ahead" given before the preview existed is not that OK.

## Workspace detection

Operates on the **repos root**, not a single git repo.

1. Repos root = `$CONTORO_REPOS_DIR` if set, else `~/repos`.
2. It must contain `.unloader_repos` (manifest repo); else **stop** and ask for the root.
3. `duckctl` is optional. Without it, read the baseline from the manifest: `git -C <repos-root>/.unloader_repos show origin/<baseline>:cpc.repos` gives each repo's pinned `version:`.
4. `gh` must be on `PATH` and authenticated (`gh auth status`). If not, warn — Step 1 falls back to `git log` subjects (noisier, no PR links, no authors).
5. The Atlassian integration must be available (`getConfluencePage` / `createConfluencePage` / `updateConfluencePage`, plus `getContentFormatGuide`). If not, **stop** before Step 3 and offer a local markdown file instead, flagging that panels are lost.

## Steps

### Step 0 — Resolve version and range (read-only)

1. **Target version** from `[version]` (normalize to `vX.Y.Z`), else from `duckctl sw version` (strip trailing `rc`) or the `release-candidate/*` branches present. Confirm the string.
2. **RC branch** per repo = `release-candidate/vX.Y.Z`. `git fetch origin`, verify it exists (local or `origin/`) in every repo; report any repo missing it and **stop**.
3. **Baseline** = previous line's **final** sw config: highest non-rc config with minor `< Y` in `duckctl sw versions` (target `v3.2.0` → highest `v3.1.*`). Ask the user to confirm or override.
4. **Per-repo baseline ref** via `duckctl sw ls <baseline>` — repos sit at heterogeneous tags (e.g. kuka `v3.1.0`, perception `v3.1.1`, common `v3.1.3`).
5. Print `repo | baseline_ref | release-candidate/vX.Y.Z` and **confirm before gathering**.

### Step 1 — Gather PRs per repo (read-only)

**Enumerate repos from the manifest, not memory:** every repo in `.unloader_repos/cpc.repos` **and** `rtpc.repos` (skip the latter only if empty). Keep low-activity/meta repos (`unloading_robot_ws`, `unloading_robot_operator_ui`, `kuka_experimental`, `contoro_utils`) — 0 PRs is a finding to state, not a repo to omit. Also include new dependency repos referenced by the RC but not yet in the manifest (e.g. `unloading_robot_msgs`, found via a "wire … into the workspace" PR in `unloading_robot_ws`). End with a coverage table (`repo | #PRs`) for all manifest repos.

For each repo, PRs merged in `baseline_ref..release-candidate/vX.Y.Z`:

```bash
git -C <repo> log --oneline <baseline_ref>..origin/release-candidate/<version>
gh -R contoroinc/<repo> pr list --state merged --search "..." --json number,title,author,labels,url,mergedAt
```

- Prefer `gh`: collect PR numbers from merge-commit subjects / `gh pr list --search "<sha>"` for commits in range, then fetch each PR's metadata.
- Fall back to `git log --no-merges` subjects when `gh` is unavailable or a repo has no PRs in range; say so in the output.
- GitHub names (`contoroinc/<name>`) come from the `url:` fields in `cpc.repos`.
- **Never invent PR numbers** — only those returned by `gh`/`git` here.
- **Harvest IT references** from commit subjects *and* bodies, noting which PR each maps to (feature links, Step 2):
  ```bash
  git -C <repo> log --pretty=format:'%h %s%n%b' <baseline_ref>..origin/release-candidate/<version> \
    | grep -oiE 'IT-[0-9]+' | sort -u
  ```
  Link as `https://contoro.atlassian.net/browse/IT-<n>`. Never invent an IT number.

### Step 1b — Strip noise and already-shipped work (before synthesizing)

A raw range is ~30% noise, and some of the rest already shipped. Filter before counting or writing, and report what was dropped and why. Drop:

1. **Merge / sync / autosync PRs** — `Merged 'X' into 'Y'`, `Sync <branch> into <branch>`, `Autosync 'main' to 'develop'`, anything by `@github-actions[bot]` (v3.2.0 task_executor alone had 39). `git log --no-merges` does **not** remove them from `gh pr list` — filter by subject and author, not commit shape.
2. **CI-only PRs** — `chore(ci):`, `fix(ci):`, `ci:`, `chore(deps):`. Out of operator tables; at most one line in an infra footnote.
3. **Already shipped in the previous line.** Ports/cherry-picks have different SHAs but keep the original `(#N)`, so match by PR number:
   ```bash
   { git -C <repo> log --format='%s' origin/release-candidate/vX.$((Y-1)).0 2>/dev/null
     for t in $(git -C <repo> tag -l "vX.$((Y-1)).*"); do git -C <repo> log --format='%s' "$t"; done
   } | grep -oP '#\K[0-9]+' | sort -u > /tmp/shipped_prs

   git -C <repo> log --format='%s' --no-merges <baseline_ref>..origin/release-candidate/<version> \
     | grep -oP '\(#\K[0-9]+(?=\))' | sort -u > /tmp/range_prs

   comm -12 /tmp/range_prs /tmp/shipped_prs      # → already shipped, exclude
   ```
   Use the previous minor's RC branch **and all its `vX.(Y-1).*` tags** (the baseline tag alone misses later cherry-picks). Not `git cherry` — adapted ports have different patch IDs. Duplicates should appear only in repos that got patch releases; otherwise suspect the baseline.

**Feature-banner overlap:** if a surviving cluster already headlined the previous notes (e.g. "auto-recovery"), present it as a *vX.Y increment* and say what shipped earlier.

Print per repo `kept | dropped (by reason)` and keep the dropped list on disk. Flag borderline cases (a ported fix later revised on `develop` is both shipped and new) rather than deciding silently.

### Step 2 — Synthesize the page bodies

**Panel conventions (all pages).** Each section opens with a panel holding only its `<h3>`; content follows *outside* it (panels can't hold tables or screenshots):
`<div data-type="panel-success"><h3>New Features for Operators</h3></div><p>…</p><table>…</table>`.
Neutral sections use `panel-custom` with an emoji icon and `#DEEBFF`; reproduce the icons and colours in the tables below exactly:

```html
<div data-type="panel-custom" data-icon=":arrow_right:" data-color="#DEEBFF"><h3>Installation Instructions</h3></div>
```

Panel types are semantic: `info` = neutral context, mechanical steps; `warning` = will break the robot or the upgrade; `success` = what the operator gains; `note` = shipped but inactive (off by default, opt-in, deferred); `error` only for something known-broken that ships anyway. Never pick a type for contrast. `panel-custom` `data-color` must be from the supported palette (off-palette hex is dropped).

#### Page 1 — `vX.Y Release Notes` (operators)

From template `285212870`.

| # | Section | Shape | Source |
|---|---------|-------|--------|
| — | *(no heading)* | `info` panel — current-version status line | generated |
| — | Supported Hardware | `panel-custom` `:wrench:` `#DEEBFF`; table `Component \| D2 \| D3 \| … \| E3 \| Notes`; one how-to-read line; one italic caveat line | generated from code |
| 1 | Installation Instructions | `panel-custom` `:arrow_right:` `#DEEBFF`; min-duckctl line, `duckctl --version` code block, "Then run in order:", numbered commands | generated |
| 2 | One-Time Steps | `warning`; numbered list, each item opening with a bold sentence | generated |
| 3 | New Features for Operators | `success`; one intro line; settings tables (screenshots inside) | generated |
| 3b | Other Features | `success`; numbered list below; then optional `note` panel | generated |
| 4 | **Recommendations for Operators** | `panel-custom` `:duck:` `#DEEBFF`; bullet list (+ image(s)), no body panel | **ad hoc — ask** |
| 5 | **Test and Validation Results** | `panel-custom` `:test_tube:` `#DEEBFF`; table directly below (placeholder paragraph while empty), no body panel | **ad hoc — ask** |
| 6 | Technical Changes | `panel-custom` `:gear:` `#E6FCFF`; bullet list | generated |
| 7 | Release History | `panel-custom` `:calendar_spiral:` `#DEEBFF`; table `Version \| Date \| What changed for operators`; links every version page | one row per version |

- **Status line** — current version, released or candidate (as of when), that the page updates with every hotfix, links to the version pages (`vX.Y.0` marked "(with the sample configuration)"). RC form: "**v3.4.1** is in release candidate (`v3.4.1rc`)". Released form: "**Current version: vX.Y.Z** released on <date>." (same date in Release History). Once tagged, never leave it saying "release candidate". All dates as `<time datetime="YYYY-MM-DD">`.
- **Supported Hardware** — rows Gripper, Camera mount, Mobile base, Conveyor (the four `hardware.revision` fields); **columns = revisions** (`D2 … E3`, every revision any component has), then Notes. Cell = **first software version supporting it** (`v3.1.0+` = v3.1.0 or earlier; `v3.3.2+`), centred; `—` = unsupported; empty = no such revision. How-to-read line: "Find the robot's `hardware.revision` in `config.yaml` in this table before installing. A cell gives …". Notes: retirements ("Rev D camera mounts are retired since v3.2.0"), partial support, conveyor ↔ base fitting. **Derive from the code at the release tags** (`git grep`/`git show <tag>:`, each repo at its pinned tag), never memory or fleet configs:
  - Kuka `kr_70_r2100/urdf/kr_70_r2100.xacro` — `gripper_revs`, `camera_mount_specific_revs`, `conveyor_mesh_revs`, mobile-base meshes; `config/hardware_compatibility.yaml` — conveyor ↔ base rules.
  - Common `utils/common_motion_tools/constants.py` `CONVEYOR_DECK_Z_M`; `common_motion_tools.py` per-gripper branches; `commander/bundles/cams_ml.py` camera mount.
  - HAL `HalSplit/revE_Driver/reve_gripper_service.py`, `hw_configuration/modbus_config.py`, `config.py` (mobile base).
  - Perception `config/calibration/sensor_config.yaml` `feasible_hw_pairs`, `scripts/run_cali.py`, `calibration/update_lidar_transform.py`.
  - Contoro Utils `config.py` — gripper / camera-mount pydantic `Literal`s.

  Supported only when URDF, motion and HAL all handle it; partial support → Notes. Caveat: "*Supported means the software has the 3D model, motion parameters and drivers for that revision.*" Ask the release owner if ambiguous.
- **Installation Instructions** — `duckctl sw reset` → `duckctl sw install vX.Y.Z -y` → verify migration / required keys → `duckctl up`, with the minimum duckctl version above when needed.
- **One-Time Steps** — whatever must happen or the duck won't start / loses a capability: config-schema migration, new required key (`device_id`), credentials, a cloud deploy that must ship with the rollout. A numbered procedure.
- **New Features for Operators** — the section the page exists for.
  - **Intro line:** what the release does for an operator and which new controls they get ("v3.4 keeps the robot unloading with fewer operator interventions, and gives operators three new controls: …"). No `code` formatting for version numbers.
  - **Settings tables:** one column per operator-facing control, two columns per table; **screenshot in the header row above the control's name, description below** — what it does, what off means, and a **Suggested:** value with the container type/situation. Screenshots are page attachments uploaded by the release owner: leave "*Screenshot to add*" and ask; never a local path.
  - **Other Features** — ~8 items at `vX.Y.0`, ranked: new controls first (matching the tables), then autonomy/reliability fixes, then visibility; patch fixes appended after. Each: **short bold headline** tagged `(new)` or `Fix —`, one or two sentences on the operator-visible outcome, not mechanism ("the robot rescans from where it stands", not "PO consumes `/rescan_requested`"), plus an `IT-<n>` / `SRT-<n>` link when one exists (only from Step 1's harvest or PR bodies). Scope limits in the headline ("automovecorr ducks only"). No "Also in this release" sweep.
  - **`note` panel** for capability that ships inactive until configured or until something else lands; name the switch. Omit when empty.
- **Technical Changes** — what a field engineer must know: schema migrations, renamed/removed parameters, required keys, interface changes forbidding mixed versions, hardware-revision gating. One bullet each, no PR numbers. A patch adding parameters or a do-not-mix constraint appends: "**vX.Y.Z adds task-executor parameters** `…` (default on) … Common and Process Orchestrator must both run vX.Y.Z."
- **Release History** — oldest first. `vX.Y.0` row: "First vX.Y release, details in <vX.Y.0 Release Notes>". Per hotfix: one operator-facing sentence, the ticket, "details in <vX.Y.Z Release Notes>"; Version cell "vX.Y.Z (release candidate)" until tagged; update the status line. If the hotfix changes what an operator sees, add an Other Features item `Fix (vX.Y.Z) — …` (one sentence, ticket, "details in …"); several fixes may get a nested `<ul>` of one-line **bold** sub-headlines (no mechanism, no PRs).

#### Page 2 — `vX.Y.0 Release Notes` (engineers), child of page 1

Same layout as a patch page so every version page reads the same (template `1622048816`).

| # | Section | Shape |
|---|---------|-------|
| — | *(no heading)* | `info` panel, two `<p>`s — headline, then status + provenance |
| 1 | Critical Instructions | `warning`; bullets opening with a bold sentence — omit when none |
| 2 | Upgrade Instructions | `info`; min-duckctl check, "run in order:" + numbered commands; bold one-time-step paragraph |
| 3 | New Features | `success`; intro line; numbered list with PR links + tickets |
| 4 | **Test and Validation Results** | `info`; placeholder line + empty table — **ad hoc, ask** |
| 5 | Silent Changes | `warning`; fixed intro line; bullets |
| 6 | Critical Changes | `panel-custom` `:rainbow:` `#E6FCFF`; bullets |
| 7 | Detailed Changes | `info`; the table |
| 8 | Change log of this page | plain `<h3>` + paragraphs |
| 9 | Sample Configuration | `warning` panel with the YAML inside |

- **Info panel** — (1) "**vX.Y.0 is the first vX.Y release, on top of vX.(Y-1).W.**" + headline changes with tickets linked, then "For the operator summary, see <vX.Y Release Notes>." (2) "**Status: release candidate.**" (or "released on <date>") + branches generated from, baseline (per-repo pinned tags), cut date, sw config name.
- **Critical Instructions** — what breaks the robot or upgrade if skipped: recalibration, "install the whole of vX.Y.0, do not mix" (name the interface), min duckctl, download size and rollback, driver fallbacks. Bold lead + one explanatory sentence.
- **Upgrade Instructions**, **Test and Validation Results** ("Results for this release will be added here."), **Silent Changes** — as on Page 3.
- **New Features** — ~8 items ranked like Other Features; fixes "Fix —"; platform/infra grouped under one "**Platform.**" item with a nested `<ul>`; shipped-but-invisible work "Support —". Each: bold headline, mechanism, `(Repo #N, #N; Repo #N)` links, tickets.
- **Critical Changes** — as on Page 3, plus per-repo `vX.(Y-1).W` → `vX.Y.0` (name repos with no changes and new repos), new/changed/removed parameters, interface/frame/kinematics breaks for anything outside the robot repos.
- **Detailed Changes** — `| Repo | Authors | Changes | PRs |`:
  - One **semantic row** per feature/fix, grouping related PRs across repos.
  - **Authors:** deduped display names. **PRs:** by repo, `<RepoDisplayName> [#N](url), [#N](url); <OtherRepo> [#N](url)`.
  - Display names: Task Executor, Common, Process Orchestrator, Perception, Contoro Utils, HAL, Teleop, Debugger, Operator UI, Kuka, WS, Msgs, KUKA KRC Driver.
  - Build/CI/test-only PRs in one final "no robot behaviour change" row.
- **Change log of this page** — what was generated when, what landed on the RC after the cut, what was open against the RC and left out, what Step 1b excluded as already shipped. Hotfixes get their own page, not an entry here.
- **Sample Configuration** — `warning` panel opening *"Use this as a reference. Do not copy-paste this text into a duck without verifying every value."*, naming this release's schema changes, with the full YAML inside the same panel as `<pre><code class="language-yaml">`. A patch that changes no config links here instead.

#### Page 3 — `vX.Y.Z Release Notes <Mon D, YYYY>` (one per patch), child of page 1

From template `1622048826` (cf. v3.4.1, v3.4.3).

| # | Section | Shape |
|---|---------|-------|
| — | *(no heading)* | `info` panel, three paragraphs |
| 1 | Upgrade Instructions | `info`; "Run in order:" + numbered commands; bold **One-Time Steps** paragraph, then "Coming from …" |
| 2 | New Features | `success`; intro line; numbered list, each fix fully explained with PR links |
| 3 | **Test and Validation Results** | `info`; table — **ad hoc, ask** |
| 4 | Silent Changes | `warning`; fixed intro line; bullets — omit when none |
| 5 | Critical Changes | `panel-custom` `:rainbow:` `#E6FCFF`; bullets (say "no breaking changes" explicitly) |
| 6 | Detailed Changes | `info`; Page 2 table; one line naming repos staying on the previous tag |

- **Info panel**:
  1. "**vX.Y.Z is a patch on top of vX.Y.W.** It fixes / changes …" (W = version it builds on — v3.4.3 sits on v3.4.1), tickets linked, then "For the full vX.Y release, see <vX.Y Release Notes>."
  2. "**Status: release candidate.**" (or "released on <date>") "Generated from `release-candidate/vX.Y.Z` (<repos that changed>) against `vX.Y.W` (<per-repo tags>); RC cut on <date>; sw config `vX.Y.Zrc`." Name skipped candidates ("It does not contain the separate v3.4.2 candidate (`v3.4.2rc`)"). "This page will be dated when vX.Y.Z is tagged. Sample configuration: unchanged, see <vX.Y.0 Release Notes>."
  3. "**Supported hardware: unchanged from vX.Y.W** (gripper …; camera mount …; mobile base …; conveyor …). Full table and notes on <vX.Y Release Notes>." — or what changed.
- **Upgrade Instructions** — `duckctl sw reset`; `duckctl sw install vX.Y.Z -y` "(use `vX.Y.Zrc` to test the release candidate)"; `duckctl up`. Then `<p><strong>One-Time Steps</strong></p>` and "**Coming from vX.Y.W: no configuration changes.** Do not add `--retag vX.Y.W` to the install: the <repos> image(s) changed, and retag would keep the old one(s)."
- **New Features** — intro ("v3.4.1 is a one-fix patch:", "v3.4.3 is a grasping patch, plus three additions for the cloud:"). Each: "**Fix — <headline>.**" + full explanation (what was wrong, why, what it does now) + `(#N, #N; Common #N)` + ticket. Related fixes under one ticket = one item with a nested `<ul>` of bold sub-headlines, each with explanation + PRs. Cloud-only items suffixed "(for the cloud)".
- **Test and Validation Results** — `Container | Goal | Measured | Runs | Pass` (bold headers). First column may be a staging container link or scan screenshot (header then "Scan"); Goal may be the fix's pass criterion; Measured may carry CPH and multipick rate; Pass = `:check_mark:`. Until filled: "**Awaiting input from the test team.** Results for this patch will be added here." above the empty table.
- **Silent Changes** — opens "These change behaviour with no switch and nothing in the UI to show it:", bullets with a bold lead and an "Expect …" consequence where useful.
- **Critical Changes** — in order: no breaking changes / `config.yaml` unchanged; which repos change ("Only Perception changes (`v3.4.0` → `v3.4.1`)"); new or newly-set parameters with defaults; "Do not mix versions within the patch: <who reads what from whom>. Install the whole of vX.Y.Z."; additive event/interface changes.
- **Detailed Changes** — bold header cells; each Changes cell ends "Jira <IT-n>." when a ticket exists; CI row last. Closing line: "The remaining <N> repos have no changes in this patch and stay at `<tag>`: <display names>."

Title date = release date; while in RC use the cut date and re-date on tag.

### Ad hoc sections — ask, never generate

**Recommendations for Operators** (per-container-type operating advice from the field: grasp mode per load, SKU switches for fixed vs mixed SKU, on-ramp dimensions and diagram) and **Test and Validation Results** (goal vs measured **CPH** / **CPI** per test container, run names, pass mark) are written each release by the release owner and test team. **Never fabricate a number, run name or pass mark.**

Emit both headings in their icon panels with a bold placeholder paragraph ("**Awaiting input from the release owner.** …" / "**Awaiting input from the test team.** …") and, for results, the empty `Container | Goal | Measured | Runs | Pass` table below it. **Ask the user** for the content and state on the page which sections await human input. A page copied from the previous release carries its recommendations and results — never keep them without asking.

Render the drafts to the user for review.

### Step 3 — Create the Confluence pages (confirmed)

Author bodies as **HTML (`contentFormat: html`), not markdown** — markdown silently drops panels. Do **not** emit storage XML (`<ac:structured-macro>`, `<ac:rich-text-body>`, CDATA); it renders as raw text. Converting a markdown page means rewriting it as HTML, not splicing fragments.

1. Show the rendered pages and **confirm** creation.
2. Call `getContentFormatGuide` with `{ toolName: "createConfluencePage" }` (or `updateConfluencePage`) first; it wins over the syntax below.
3. On approval, create as **drafts** in space `Software1`: `vX.Y Release Notes` (if missing) first, then the version page (`vX.Y.0 Release Notes` or `vX.Y.Z Release Notes <Mon D, YYYY>`) with **parent = the notes page**, then update the notes page's links with the child's real URL. Read the templates as HTML for structure and the latest real pages (v3.4 and children) for tone — a markdown fetch drops every panel.
4. Read the pages back as HTML and check panels, tables, media and code block survived. Return the URLs. **Never publish** a page this command created.
5. Atlassian unavailable → write local markdown files and return the paths, noting panels are lost.

#### Panel syntax

```html
<div data-type="panel-info"><p><strong>Current version: v3.4.0</strong>, release candidate…</p></div>
<div data-type="panel-warning"><h3>One-Time Steps</h3></div><ol><li>…</li></ol>
<div data-type="panel-custom" data-icon=":gear:" data-color="#E6FCFF"><h3>Technical Changes</h3></div><ul><li>…</li></ul>
```

Types: `info`, `note`, `warning`, `success`, `error` (`tip` = `info`). Legal panel children: paragraphs, headings, lists, code blocks, rules. **Illegal: tables, expands, blockquotes, nested panels** — so every table (settings, results, Release History, Detailed Changes) lives outside panels.

**Preserve hand-added media:** on update, copy every `data-type="media"` node (`data-id`, `data-collection`) verbatim; never invent media IDs; leave media on the page that owns it (moving it drops it unless re-uploaded).

### Step 4 — Sync the pages and Jira (`sync` / `update`)

Re-runnable while the RC is open, after `/release-ship` for late fixes, and **after every hotfix**.

1. **Resolve and gather** as Steps 0–1b (same range confirmation).
2. **Map PRs to features.** Read the Jira epic (`/release-scope`: project `SRT`, epic summary `vX.Y`, features = `parent = <epic>`, subtasks = `parent in (<features>)`) and ticket descriptions. A PR belongs to a feature when the ticket's `## Pull requests` section (or a hand-written PR table) lists it; otherwise match on content as `/release-scope sync` does. Never force a mapping.
3. **Jira** (skipped with `--confluence`) — per `/release-scope` "Linking PRs": add each newly matched **high-confidence** PR with its current state to the ticket's `## Pull requests` section, replacing only that section; leave hand-written PR tables alone; mark others' tickets **(owner: Name)** in the preview.
4. **Confluence** (skipped with `--jira`):
   - Find `vX.Y Release Notes*` in `Software1` (CQL) and its descendants (`vX.Y.0 Release Notes`, one `vX.Y.Z Release Notes*` per patch). No notes page → offer create mode, never guess another page. No page for the synced version → create it as a child from its template. Sections the owner added to a template since are proposed in the preview, never added silently. Rename a legacy `vX.Y Release Details` child to `vX.Y.0 Release Notes` (say so). Read every page you touch as HTML.
   - **Old layouts** (say so in the preview): Detailed Changes / change log / sample config still on the notes page → move them to the `vX.Y.0` page; a `vX.Y.0` page with a Behaviour Changes panel and no Critical Instructions → restructure to Page 2, keeping Detailed Changes.
   - **Version page being synced:** regenerate provenance, Critical Instructions, New Features, Silent / Critical Changes, Detailed Changes (and sample config on `vX.Y.0`); end each Detailed Changes cell with "Jira <key>." for the step-2 feature (nothing when unmatched; no extra column); on `vX.Y.0` append a dated change-log paragraph. Other versions' pages are untouched.
   - **Notes page:** update status line, Instructions version, One-Time Steps and Technical Changes when the gather changes them; add the Release History row for a new version. Re-derive **Supported Hardware** at the new tags: unchanged → leave it; newly supported → cell `vX.Y.Z+` (add the column if new); dropped → `—` plus a Notes entry. Touch Other Features only for an added/removed/changed operator-visible feature, proposing wording in the preview.
   - **Hand edits win.** Every difference from what this command last wrote is the owner's edit: carry it over verbatim (media included), never "fix" it back; a feature the owner removed stays removed. Ad hoc sections are always carried over.
   - Keep each page's status and title. Published pages are updated in place (`versionMessage: "release-notes sync"`) — that write is live; say so before the OK.
5. **Preview**, one block: Jira PR lines per ticket; notes-page status/history changes, proposed feature edits, changed upgrade/migration steps, every hand-edited block kept; version-page Detailed Changes rows added/removed/changed, Silent/Critical Changes added/dropped, sample-config changes; unmatched merged PRs and features with no merged PR. One question: apply all / apply some (which) / cancel.
6. On approval write Jira, then the version page, then the notes page (`updateConfluencePage`, HTML, `getContentFormatGuide` once first), each with the `snapshotToken` from its read — a conflict means the owner edited meanwhile: re-read and merge, never overwrite. Return page URLs and tickets touched.

## Rules

- **Read-only until Step 3** (or the Step 4 write).
- **Confirm** the range (Step 0.5), the rendered pages (Step 3.1), and the single sync preview (Step 4.5).
- **Never invent** PR numbers, links, authors or tickets — every entry traces to Step 1 output or PR bodies; if unsure, omit.
- **Never generate** Recommendations for Operators or Test and Validation Results.
- **Drafts only** for new pages; never auto-publish; `sync` never changes draft/published status.
- **Sample config** is always a "verify every value" reference in a `warning` panel, never ready-to-apply.

## The release command family

Run in this order; each assumes the previous one succeeded. `/release-backmerge` is the exception —
it is re-runnable and optional, any time the RC is open.

| Command | Does |
|---------|------|
| `/release-cut` | Cut `release-candidate/vX.Y.Z` branches + the `vX.Y.Zrc` sw config |
| `/release-backmerge` | Merge the RC back into `develop` (re-runnable; never deletes the RC) |
| `/release-check` | Read-only readiness audit of the RC — BLOCKERS / WARNINGS / READY |
| `/release-ship` | Merge → tag + GitHub Release → `duckctl sw save` → verify the build |
| `/release-notes` | The operator Release Notes page + one child page per version (vX.Y.0, each patch); `sync` refreshes them (after every hotfix) and links PRs into the SRT feature tickets |

**Two names, always distinct:** the product-repo git **branch** is `release-candidate/vX.Y.Z`
(identical in every repo — cross-repo CI triggers on it, never rename it); the `duckctl sw`
config is `vX.Y.Zrc` for the RC and `vX.Y.Z` for the release. This command reads the branches.

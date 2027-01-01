# dot-claude

Custom [Claude Code](https://claude.com/claude-code) slash commands for the unloader development workflow — PRs, review, git, releases and stacks.

Based on [tomzx/dot-claude](https://github.com/tomzx/dot-claude).

## Setup

```bash
git clone git@github.com:stex2005/dot-claude.git ~/.dot-claude
cd ~/.dot-claude
./install.sh
```

This copies commands to `~/.claude/commands/`, helper scripts to `~/.claude/scripts/`, and three
reference docs to `~/.claude/docs/`. The commands cite those docs by absolute path at runtime,
because they run with the workspace as cwd, not this repository — so all three must be installed,
and `./install.sh` has to be re-run after pulling changes to any of them:

| Doc | Cited by | Carries |
|---|---|---|
| `stacked-pr-workflow.md` | `stack-*` | the canonical guard and manifest schema |
| `gh-stack-json-reference.md` | `stack-*` | the `.stack` jq snippets |
| `pr-workspace-resolution.md` | `pr-*` | how to find the workspace root, the branch, the checkout holding it and the PRs from any cwd — `~/ros_ws/src` is not a git repo |

## Commands

Names are `<area>-<verb>`: `pr-*` for one PR, `git-*` for local repo work, `release-*` for the
release line, `stack-*` for `gh stack` stacks.

### PR lifecycle
| Command | Description |
|---|---|
| `/pr-create` | Lint, format, and open a PR for the current branch |
| `/pr-checkout` | Check out a PR/branch in the main `ros_ws` checkouts across sibling repos, freeing it from worktrees |
| `/pr-sim` | Debugger sim session for PRs or branches — detached worktrees, catkin overlay, own ROS master and port (`scripts/pr_session.sh`). `check` / `update` / `up` / `down` / `status` / `quit` / `list` |
| `/pr-scene` | Regression scene suite in `~/Data/scenes` — add a critical scene (field container, upload or session), trim the boxes picked before it through a sim session's debugger (box ids kept), name it, record what it checks (`scripts/scene_suite.sh`). `load` / `list` / `check` / `index` |
| `/pr-next` | What's left on the PR you're on, in order, then hands off the next step |
| `/pr-reply` | Answer reviewers' comments on your PR — fix or explain, one at a time, on your go-ahead |
| `/pr-merge` | Merge a PR and its sibling-repo PRs — order, stacked parents, rebases, checks, preview, then clean up (`check` = read-only) |
| `/pr-cleanup` | Clean up after one merged PR and its siblings — worktrees, branches, CI branches, plans, overlays |

### Review and cleanup
Run in this order, one session each: `/pr-code-fix` → `/pr-code-cleanup` → `/pr-naming-cleanup` →
`/pr-test-cleanup` → `/pr-review` again on the result. `/pr-next` reports where a PR is in that
ladder.

| Command | Description |
|---|---|
| `/pr-review` | Comprehensive code review of a PR (`ask` to decide severity/fix per finding) |
| `/pr-explain` | Explain a PR and its siblings: the problem, each behaviour change before vs after (traced to code), what stays the same, interfaces, tests. Read-only |
| `/pr-code-fix` | Review a PR and fix what the review finds, one finding at a time, on your go-ahead, then test |
| `/pr-code-cleanup` | Simplify, restructure and shorten the code around a PR with behaviour unchanged, one finding at a time on your go-ahead (use instead of `/simplify`) |
| `/pr-test-cleanup` | Keep the suite lean: trim circular, over-mocked, implementation-pinned, duplicate or non-essential tests around a PR (also ones it doesn't touch), on your go-ahead |
| `/pr-naming-cleanup` | Check that a PR's names match the module's and codebase's conventions (one term per concept, same patterns, units, log tags); renames on your go-ahead, asks when the codebase is split |
| `/pr-review-post` | Turn `/pr-review` findings into short, human-like comments in one pending review, sent only when you submit it at the end |

### Git
| Command | Description |
|---|---|
| `/git-commit` | Lint, format, commit across workspace repos; `push` to push after committing |
| `/git-rebase` | Rebase on the PR's base (or a given one, e.g. `hybrid-ert`) and push with lease |
| `/git-cleanup` | Sweep finished branches across sibling repos — worktrees, branches, remotes, stashes, plans |
| `/issue-create` | Create a GitHub issue with background, acceptance criteria, and time budget |

### Release line
| Command | Description |
|---|---|
| `/release-cut` | Cut `release-candidate/vX.Y.Z` branches + the matching duckctl sw config |
| `/release-backmerge` | Merge the RC back into `develop` (re-runnable; never deletes the RC) |
| `/release-check` | Read-only readiness audit of the RC |
| `/release-ship` | Merge RC → main, tag, save the sw version, verify the image build (dry run first) |
| `/release-notes` | Confluence release notes for a release line, plus one page per version |
| `/release-scope` (skill) | Manage a release's features on the Jira SRT board; link PRs into tickets |

### Stacks (`gh stack`)
| Command | Description |
|---|---|
| `/stack-sync` | `gh stack sync` every repo's stack — retarget, rebase, push, prune after a merge |
| `/stack-merge` | Merge a stack up to a chosen step across repos, with preview and confirmation |

Start, add and submit stacks with `gh stack init` / `add` / `submit` directly — see
`docs/stacked-pr-workflow.md`.

## License

MIT. See [LICENSE](LICENSE).

# dot-claude

Custom [Claude Code](https://claude.com/claude-code) slash commands for development workflows — stacked PRs, code review, issue management, planning, and more.

Based on [tomzx/dot-claude](https://github.com/tomzx/dot-claude).

## Setup

```bash
git clone git@github.com:stex2005/dot-claude.git ~/.dot-claude
cd ~/.dot-claude
./install.sh
```

This copies commands to `~/.claude/commands/`, helper scripts to `~/.claude/scripts/`, and the two canonical
stacked-PR reference docs to `~/.claude/docs/`. The `stack-*` commands cite
`~/.claude/docs/stacked-pr-workflow.md` and
`~/.claude/docs/gh-stack-json-reference.md` by absolute path at runtime, so both
must be installed for those commands to work — re-run `./install.sh` after
pulling changes to either file.

## Commands

### Stack workflow
| Command | Description |
|---|---|
| `/stack-commit` | Classify changes against the plan, commit to the correct step branch, auto-advance |
| `/stack-create-pr` | Create PRs for all steps or a single step across repos, with cross-references and stack/cross-repo tables. Retarget after merges |
| `/stack-create-diagram` | Visualize the PR stack as a draw.io matrix diagram (supports forks) |
| `/stack-create-summary` | Generate or update a text summary of the stack — goals, repos, changes, status, risks, and features |
| `/stack-status` | Dashboard of step branches, PRs, and plan status per repo |
| `/stack-rebase` | Rebase the full chain of step branches when the base moves |
| `/stack-checkout` | Check out a specific step branch across all repos |

### Planning
| Command | Description |
|---|---|
| `/start-plan` | Break work into numbered phases before starting |
| `/save-plan` | Persist the current plan to disk |
| `/resume-plan` | Pick up where you left off on a saved plan |
| `/prune-plans` | Analyze and clean up stale plans |

### Code review & PRs
| Command | Description |
|---|---|
| `/pr-next` | What's left on the PR you're on — commit/push, rebase, CI, threads, draft, reviewers, PR body, release ticket — in order, then hands off the next step |
| `/release-next` | What to work on next across the release plan — ranks SRT release tickets, your PRs and review requests against the cut date and your priority order |
| `/pr-create` | Lint, format, and create a pull request for the current branch (`/create-pr` kept as an alias) |
| `/pr-review` | Comprehensive code review of a GitHub PR (`ask` to decide severity and how to fix each MUST/SHOULD/MAY interactively) |
| `/pr-comment` | Turn `/pr-review` findings into short, human-like, actionable PR comments — drafted one at a time, posted on your go-ahead |
| `/pr-fix` | Fix `/pr-review` findings one at a time — analyze and propose each fix, change the code on your go-ahead, then test and move on |
| `/pr-merge` | Merge a PR and its sibling-repo PRs — finds the set, stacked parents and rebases (incl. `--onto` after a squash), order by dependency, checks CI/tests/reviews/overlaps, previews, merges on your go-ahead, then cleans up |
| `/pr-cleanup` | `/cleanup` for one merged PR and its sibling-repo PRs — worktrees, branches, temporary CI branches, plans/specs, dependents and session leftovers, verified before removal |
| `/pr-session` | Debugger sim session for PRs or branches — detached worktrees, catkin overlay, own ROS master and debugger port (`scripts/pr_session.sh`, installed to `~/.claude/scripts/`). `check` / `update` / `up` / `down` / `status` / `quit` / `list`, with natural synonyms |
| `/address-pr-comments` | Review and address PR comments with user approval per comment |
| `/handle-pr-comment` | Reply to a specific PR comment, implement or explain rejection |
| `/commit` | Lint, format, and commit changes on the current branch |
| `/rebase` | Rebase current feature branch on default branch and push |

### Issues
| Command | Description |
|---|---|
| `/create-issue` | Create a GitHub issue with background, acceptance criteria, and time budget |
| `/prepare-issue` | Analyze an issue, assess info sufficiency, create implementation plan |
| `/handle-issue-comment` | Reply to an issue comment using codebase context |
| `/label-issue` | Auto-label an issue based on its description |

### Documentation & specs
| Command | Description |
|---|---|
| `/directory-to-spec` | Convert a directory's code into specification files |
| `/spec-review` | Review a spec for ambiguities, inconsistencies, missing info |
| `/divio-documentation` | Generate docs following the Divio/Diataxis system |
| `/create-diagram` | Create a draw.io XML diagram from code or description |

### Testing
| Command | Description |
|---|---|
| `/run-tests` | Run the task-executor pytest suite locally — sources the common `.env`, pulls the S3 `boxes.json` fixture. Optional arg: test path, `-k <pattern>`, `e2e`, or `cov` |

### Maintenance
| Command | Description |
|---|---|
| `/cleanup` | Clean up after finished branches — anchors on the current repo and branch, pulls in matching branches in sibling repos, verifies no follow-up is owed, then offers an interactive selection of worktrees, branches, remotes, stashes, plans and specs to delete |

### Skills
| Skill | Description |
|---|---|
| `/release-scope` | Manage an upcoming release's features on the Jira SRT board (one epic per release) — `list`, `add`, `update`, `remove`, `prioritize` (ranked list → Jira priorities), `sync` (link PRs into tickets); every write is previewed first |

## License

MIT. See [LICENSE](LICENSE).

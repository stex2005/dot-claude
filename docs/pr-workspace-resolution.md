# Resolving the workspace, branch, checkout and PRs

Every `pr-*` command starts by answering the same four questions, and has to answer them from
whatever directory it was run in — including `~/ros_ws/src`, which holds the repos but is **not** a
git repo itself (`git branch --show-current` there fails, and `gh` has no repo context). Work
through the steps below before asking the user anything: a branch name, a PR number or a working
directory that these steps can find is not a question worth asking.

## 1. The workspace root

The directory whose children hold the repos — `<root>/*/.git`. Normally `~/ros_ws/src`.

- cwd is inside a repo or a worktree: `git rev-parse --show-toplevel`, then walk up until `*/.git`
  matches. A main checkout is `<root>/<repo>`. A worktree is `<root>/.worktrees/<name>/<repo>` when
  the session holds several repos, and `<root>/.worktrees/<name>` when it holds one — both layouts
  are in use, so the root is one to three levels up.
- cwd is not in a repo: walk up from cwd until `*/.git` matches.

## 2. The repos

```bash
ls -d "<root>"/*/.git            # ducktools, kuka_experimental, unloading_robot_*
```

Address them with `git -C <repo>`. Don't `cd` — it prompts, and these commands run with the
workspace as cwd.

## 3. The branch, and the checkout that holds it

`git -C <repo> worktree list` lists every checkout of that repo with the branch it has out: the main
one at `<root>/<repo>` plus one row per worktree under `<root>/.worktrees/`, as an absolute path, so
it doesn't matter which of the two layouts a worktree uses. That is where a branch actually lives —
the main checkouts are usually on `develop`, and the feature branch is in a worktree.

```bash
git -C unloading_robot_hal worktree list
/home/stefano/ros_ws/src/unloading_robot_hal                                 14f7db1 [develop]
/home/stefano/ros_ws/src/.worktrees/retire-gripper-revd/unloading_robot_hal  5654846 [refactor/stefano/retire-revd/step2-collapse-d-branches]
```

Pick the branch, in this order:

1. named in the arguments → use it;
2. cwd is inside a repo or a worktree → `git branch --show-current` there;
3. a branch named or worked on earlier in this conversation → use it;
4. otherwise shortlist and ask. There are usually dozens of worktrees and several branches with
   commits from the last hour — other sessions are working too — so a single candidate is the
   exception, and guessing picks someone else's branch:

   ```bash
   for d in "<root>"/*/.git; do r=${d%/.git}
     git -C "$r" worktree list --porcelain | awk '/^branch /{b=$2; sub("refs/heads/","",b); print b}' \
       | while read -r b; do echo "$(git -C "$r" log -1 --format=%ct "$b") $b ${r##*/}"; done
   done | sort -rn
   ```

   Drop the protected branches (`main`, `master`, `develop`, `release-candidate/*`), then offer the
   top few by last commit and by how many repos hold them, each row with its repo count, last commit
   and open PR numbers, through `AskUserQuestion`. That is a pick between real candidates — it is
   not the same as asking the user to type a branch name, which these steps exist to avoid. Nothing
   left after the protected branches → say there's no branch in progress and stop.

Then work in the checkout that already has the branch out, per repo. Only ask where to work when a
repo has the branch but no checkout of it (`git -C <repo> branch --list <branch>` hits while no
`worktree list` row does).

## 4. The PRs

`gh` takes no `-C` and has no repo context at the workspace root, so name the repo with `-R`. The
slug is the `<owner>/<repo>` in the remote URL, without the `.git`:

```bash
git -C unloading_robot_hal remote get-url origin
git@github.com:contoroinc/unloading_robot_hal.git          # -> contoroinc/unloading_robot_hal

gh pr list -R contoroinc/unloading_robot_hal --head "<branch>" --state all \
  --json number,state,isDraft,url,title,body,baseRefName
```

Read the remote of **every** repo — they don't all share an owner. Nine are `contoroinc/<repo>`,
but `unloading_robot_grasp_policy` is `stex2005/unloading_robot_grasp_policy`, so a slug built from
the directory name resolves to a repository that doesn't exist (`GraphQL: Could not resolve to a
Repository`). `gh pr view`, `gh pr diff`, `gh pr ready` and `gh api` all take the same `-R`.

A repo that has the branch but no PR has no CI either, which is worth reporting. A repo with no row
for the branch is simply not part of this change.

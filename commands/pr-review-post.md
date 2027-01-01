---
description: Turn /pr-review findings into PR comments — drafted one at a time, short, human-like and actionable, held as pending comments in one review and sent only when you submit it at the end.
allowed-tools: Bash(gh *), Bash(git *), Read, Write, Grep, Glob
argument-hint: <pr-number|url> [finding numbers]
---

## Goal

After a `/pr-review`, turn its findings into comments a teammate would write: a little context, the concrete failure, one clear ask. Draft them one by one into **one pending review**, and submit that review at the end. Nothing is visible to the author, and nothing sends a notification, until the submit.

Posting each comment on its own (`gh api .../pulls/<n>/comments`) is what this command used to do and is what it must not do: GitHub wraps every standalone inline comment in its own review, so five comments become five "reviewed" entries in the timeline and five notifications, arriving while the review is still half-written.

## Input

- Use the findings from the `/pr-review` earlier in this conversation. If there isn't one, run `/pr-review $ARGUMENTS` first.
- Resolve the PR, its repo and its head commit with `~/.claude/docs/pr-workspace-resolution.md`; every `gh` call below needs `-R <owner>/<repo>`.
- If the arguments name finding numbers, draft only those. Otherwise go through them in priority order (MUST, then SHOULD, then MAY).
- Before drafting, ask whether any decisions have changed findings, e.g. "these two PRs merge together". Then drop or reword the findings those decisions affect.
- Before showing a draft that suggests a fix, read the code around it and check that the fix works. If the finding turns out narrower or the agreed fix doesn't hold, say so first, even if the severity or resolution was already agreed.

## Drafting each comment

One finding per comment. Keep it to 2–4 short sentences in one paragraph; add a second only if it's really needed. The first draft should already read like a quick note to a teammate, so the user doesn't have to ask for "more human-like".

1. **Context, one sentence.** Say what the code does here that matters. Don't re-explain the PR.
2. **The failure.** Give the concrete scenario and its effect ("the arm runs the full trajectory after TE thinks it stopped"). When it's a race or an edge case, say how likely it is, for example "usually a few ms, up to the 1 s timeout".
3. **The ask.** Phrase it as a question or suggestion ("Could `dispatch()` check…?"). Name the function or line, but don't paste a full implementation.

These three are ingredients, not a template: merge them and lead with the point. Cite only the one or two symbols the reader needs. For example:

> Small one for the TE branch: the msg says -1 means the planner numbers the box, but only `UpdateBoxWall` does that. On init the -1 just stays (`sequence_manager.py:235`), so those boxes would all end up as `Box_-1`. Nothing sends -1 there today, but could init number them too, and warn so we'd notice a caller that forgot its id?

Tone and style:
- Write like a colleague: "we", "could we", "I think". Assume competence.
- Don't use severity labels like MUST or SHOULD. For small things, start with "Minor:".
- Don't use reviewer-speak ("Per the review…", "This PR introduces…").
- Cite `file:line` or symbols in backticks. Refer to other comments by file and line ("the gateway race in `gateway.py:156`"), never by "above" or "below". Inline comments on different files don't appear in order.
- Comments in the same pending review all land together, so one may refer to another. Only mention a comment on a **different** PR if it is already submitted.
- Fold in context the user gives you (e.g. "we need debugger changes"), in their framing.

## The pending review

Write every body to a file in the scratchpad and pass it with `-F body=@<file>`, so backticks and quotes survive.

1. **Open the review** before the first comment, empty and pending (no `event`):

   ```bash
   pr=$(gh pr view <n> -R <o/r> --json id,headRefOid)
   gh api graphql -f query='mutation($pr:ID!,$oid:GitObjectID!){addPullRequestReview(input:{pullRequestId:$pr,commitOID:$oid}){pullRequestReview{id}}}' \
     -F pr=<id> -F oid=<headRefOid> --jq .data.addPullRequestReview.pullRequestReview.id
   ```

   GitHub allows one pending review per person per PR. Check first with `gh pr view <n> -R <o/r> --json reviews --jq '.reviews[] | select(.state=="PENDING")'` — if one is already open, reuse its id and say so; never open a second.

2. **Add each comment** to that review as a pending thread:

   ```bash
   gh api graphql -f query='mutation($rev:ID!,$path:String!,$line:Int!,$body:String!){addPullRequestReviewThread(input:{pullRequestReviewId:$rev,path:$path,line:$line,side:RIGHT,body:$body}){thread{id}}}' \
     -F rev=<reviewId> -F path=<path> -F line=<n> -F body=@<file>
   ```

   - A range: add `startLine:<a>,startSide:RIGHT`.
   - A whole file rather than a line: `subjectType:FILE` and no `line`.
   - Check the line text in the PR head before adding it.
   - GitHub only accepts a thread on a line in the PR diff. If the line isn't in the diff, put the point in the review body instead and say so with the draft.

3. **Cross-cutting points** — anything that isn't about one line — go in the **review body**, drafted last so it can refer to the comments. Pass it with the submit.

4. **Submit** only when the user says the review is done:

   ```bash
   gh api graphql -f query='mutation($rev:ID!,$body:String){submitPullRequestReview(input:{pullRequestReviewId:$rev,event:COMMENT,body:$body}){pullRequestReview{url}}}' \
     -F rev=<reviewId> -F body=@<file>
   ```

   `event: COMMENT` always. Never `APPROVE` or `REQUEST_CHANGES` unless the user asks for that in those words.

5. A finding on a branch with **no PR yet** can't go in a review. Put it in the body of the closest related PR's review and open by naming the branch ("One for the TE branch, since it doesn't have a PR yet").

## Loop

1. Show one draft at a time. Use a heading with the PR and anchor (`te#955 · gateway.py:156`), then the body as a blockquote.
2. The user may say "simpler", "shorter", "minor", or add context. Redraft and show it again. Don't add it to the review yet.
3. Add a comment to the pending review only on an explicit go-ahead ("add it", "post it", "go"). Rewording or reverting a draft is not a go-ahead. If the go-ahead comes with a new idea ("post it, or maybe an enum?"), redraft and confirm. "Next" skips the draft.
4. After adding one, say it's pending and how many are in the review. There is no URL yet — pending comments have none.
5. A pending comment is private, so fix a wrong one by deleting and re-adding, leaving no trace: list them with `gh api repos/<o>/<r>/pulls/<n>/reviews/<id>/comments`, then `gh api repos/<o>/<r>/pulls/comments/<id> -X DELETE`. To start over, drop the whole review with `gh api repos/<o>/<r>/pulls/<n>/reviews/<id> -X DELETE`.
6. End each step by saying which drafts are still undrafted or unadded, and that the review is still unsubmitted.

## Submitting

Before the submit, show the review as the author will see it: every comment with its anchor, in file order, plus the body. Submitting is the one outward action here — confirm the exact mutation first, then give the review URL.

After submitting, point out anything in the text that's now wrong, such as a reference to a comment that was dropped. Offer to fix it by editing (`gh api repos/<o>/<r>/pulls/comments/<id> -X PATCH -F body=@<file>`), not by deleting and reposting.

If the user stops mid-way, leave the review pending and say so, with the count — it waits, invisible, until the next run picks it up.

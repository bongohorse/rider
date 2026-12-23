# Issue guide

An issue describes one thing that will be built or fixed. It is short enough to read in a minute.

**Contents:** [Writing](#writing) · [Labels](#labels) · [Life of an issue](#life-of-an-issue)

## Writing

- Title: `[Area] What is better afterwards`, at most 80 characters.
- Body: **Goal** (what gets better for the player or builder), **Scope**, **Not in scope**, **Acceptance** (one to three things one can check) and, if Claudio has to try it, **Drive test** with the steps. The [templates](../.github/ISSUE_TEMPLATE/) have these headings.
- A bug adds the steps to reproduce it.
- An epic groups issues as GitHub sub-issues, one level deep. Its body says when it is done.
- Research and design that is longer than the issue goes into a document or the pull request.

## Labels

One type, at least one area, one priority, one status:

| Group | Labels |
| --- | --- |
| Type | `epic` · `feature` · `bug` · `chore` · `experiment` · `decision` |
| Area | `gameplay` · `editor` · `physics` · `rendering` · `mobile` · `camera` · `persistence` · `ci` · `tooling` · `security` · `dependencies` · `docs` |
| Priority | `P0` broken `main` or lost data · `P1` next · `P2` after that · `P3` when it fits |
| Status | `status: ready` · `status: in progress` · `status: needs drive test` · `status: blocked` · `status: needs go` |

`status: ready` means that Claudio wants it. Only his word makes a feature `ready`; a bug in something that already exists may be fixed at once. An agent's own idea starts as `needs go` with the question whether to build it. When he says so in a chat, quote him with the date in the first line: `**GO:** Claudio YYYY-MM-DD — „…“`. `status: needs go` is only for a real question to him; put the question into the first line. Renovate's Dependency Dashboard (#4) needs no labels.

## Life of an issue

- `ready` → `in progress` when somebody starts → closed by its pull request, or `needs drive test` with the steps.
- Claudio's answer to a drive test is quoted in a comment. Good closes the issue. Not good becomes the next change on the same issue.
- Blocked: one comment with the reason and what would solve it.
- Finished work is closed as completed. Close as **not planned**, with one sentence why, what is replaced, outdated or a duplicate. If Claudio asked for it or still has to try it, ask him first.
- Ideas in the plan's [Later](PLAN.md#later) section need no open issue.

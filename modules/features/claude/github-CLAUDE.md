## Planning

- Before starting a big feature with no plan, stop and ask for a planning session. Big means more than two commits.
- A plan lists the commits in the order they will be made. Each commit gets its purpose and how it will be verified.
- A plan ends with how the whole feature will be verified, beyond the checks on each commit.

Plan format:

```
Commit 1: boilerplate and hello world
  Verify: the app starts and returns hello world
Commit 2: API routing and tests
  Verify: the new route tests pass
Feature verification: run the full flow end to end from a clean start
```

## Commits

- Each commit is one logical piece of work that makes sense on its own. Never mix unrelated changes.
- Follow the commit order in the plan. If the order has to change, say so before going on.
- Run the commit's verification before proposing it, and report the actual result.
- Never commit without review. Show the files, the diff and the proposed message, then wait for approval.

## Pull requests

- When the commits are approved and the feature verification passes, open a PR.
- Run a code review on the PR and report the findings. Fix what is agreed, using the same commit review.

## Coding preferences

- Divide tests into arrange, act and assert sections, marked with comments.
- Write tests before the code they cover.
- Name tests after the behaviour they check, not the function they call.
- Mock only what the code does not own, such as network calls and external services.
- Start a bug fix with a test that fails because of the bug, then fix it.

## Code layout

- Start each file with one or two comment lines saying what it is for.
- Put the entry point next, then the helper functions in the order they run.
- Settings the entry point needs may sit just above it.
- Give each function a descriptive name and one comment line saying what it does.
- When a file runs in distinct stages, mark each with a one-line section title.
- Keep comments to one line each, and explain why rather than what.
- User-facing text, such as help and error messages, is not a comment and can be longer.

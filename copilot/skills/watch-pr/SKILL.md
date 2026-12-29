---
name: watch-pr
description: One pass over a pull request stack that addresses new Copilot review comments and fixes failing checks caused by the stack. Built to run on a schedule, as in /every 15m /watch-pr <pr-url>.
disable-model-invocation: true
---

# Watch a PR

Target: `$ARGUMENTS`, a PR URL or number. Cover the target PR and every other open PR in its stack.

This skill usually runs on a schedule. Each run does one pass and stays quiet when nothing changed.

Running this skill, including on a schedule, is the user's request to do what `address-copilot-feedback` does for this stack. That means fixing valid Copilot comments and failures this stack caused, rebasing the layers above a fix, pushing with `--force-with-lease`, and resolving fixed threads. It does not cover rebasing onto trunk, rerunning jobs, posting replies, comments, or reactions, requesting reviewers, marking PRs ready, or merging.

Keep a table in the session database of thread IDs you declined and how many runs in a row found nothing new. Later runs read it.

## One pass

1. **Check state.** For every open layer, run `gh pr view <n> --json state,headRefOid,mergeable,mergeStateStatus`. If the target PR is merged or closed, say so and stop this schedule.
2. **Conflicts.** If any layer is `CONFLICTING`, do not fix anything this run. Report which layers conflict, suggest `/restack <pr>`, and stop this schedule.
3. **Copilot comments.** Look for unresolved threads from `copilot-pull-request-reviewer` that are not in the declined table. If any exist, read `~/.copilot/skills/address-copilot-feedback/SKILL.md` and follow it for the stack. Add newly declined thread IDs to the table.
4. **Checks.** For each layer, run `gh pr checks <n> --json name,state,bucket,link,workflow`. Exit code 8 means checks are still pending, not an error.
   - Read logs for each check in the `fail` bucket: `gh run view <run-id> --log-failed` for Actions, or the check `link` for other CI.
   - If the failure comes from a change in this stack, fix it on the layer that owns the code, run the same check locally, and commit. Propagate and push with the steps from `address-copilot-feedback`.
   - If the failure has nothing to do with the diff (a known flake, an infrastructure error, or a test the stack never touches), leave it alone and list it.
5. **After a push, end the pass.** New heads restart checks and Copilot reviews, so the next run evaluates them.

## Output

- **Nothing new** (no new Copilot threads, no new failures, checks pending or a review outstanding): print one line with the pending check count and add one to the no-change counter. After 8 runs in a row with nothing new, report what is still pending and stop this schedule.
- **Work done:** print the reports from the steps that ran, and reset the counter.
- **Clean:** say the stack is clean, list the declined threads, and stop this schedule. Clean means, on every layer:
  - Copilot reviewed the current head: a review by `copilot-pull-request-reviewer` has `commit { oid }` equal to `headRefOid`. Skip this condition when earlier pushes to the PR never got a new Copilot review.
  - The only unresolved Copilot threads are ones in the declined table.
  - `gh pr checks <n> --required --json bucket` shows only `pass` or `skipping`.

If a Copilot comment repeats a point you already declined, decline it again. Do not change the code back and forth.

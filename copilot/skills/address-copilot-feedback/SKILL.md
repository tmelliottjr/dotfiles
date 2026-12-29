---
name: address-copilot-feedback
description: Check each unresolved Copilot review comment on a pull request and every PR in its stack, fix the valid ones, and resolve the threads that are fixed. Never replies on the PR. Safe to repeat on a schedule.
disable-model-invocation: true
---

# Address Copilot feedback

Target: `$ARGUMENTS`. It is a PR URL or number. When it is empty, use the PR for the current branch. Cover the target PR and every other open PR in its stack.

Running this skill is the user's request to fix valid comments, rebase the layers above a fix, push the stack with `--force-with-lease`, and resolve the threads that are fixed. It never posts replies, comments, or reactions, never dismisses or submits reviews, and never requests reviewers.

## Steps

1. **Find the PRs.** Run `gh pr view <pr> --json number,headRefName,baseRefName,state`. List the stack layers with `gh stack view --json` in the checkout that holds the branch. If no local stack holds it, run `gh stack checkout <pr>` in a clean worktree. If the PR is not part of a stack, handle only the target PR.
2. **Load unresolved Copilot threads.** For each PR, page through `reviewThreads` with GraphQL and keep threads where `isResolved` is false and the first comment author is `copilot-pull-request-reviewer`:
   ```bash
   gh api graphql --paginate -f owner=<owner> -f repo=<repo> -F number=<n> -f query='
     query($owner:String!, $repo:String!, $number:Int!, $endCursor:String) {
       repository(owner:$owner, name:$repo) { pullRequest(number:$number) {
         reviewThreads(first:100, after:$endCursor) {
           pageInfo { hasNextPage endCursor }
           nodes { id isResolved isOutdated path line originalLine
             comments(first:20) { nodes { author { login } body url } } } } } } }'
   ```
   Leave threads from people alone, but list them in the report.
3. **If no threads are left,** say so in one line per PR and stop. Do not fetch, rebase, or push.
4. **Validate each thread** against the current code on that PR branch, not just the diff hunk in the comment. Put each thread in one of three groups:
   - **Fix:** the comment is correct and in scope.
   - **Already fixed:** current code no longer has the problem, often when `isOutdated` is true.
   - **Decline:** the comment is wrong, conflicts with repository conventions, or belongs in a different PR. Write a one-line reason.
5. **Fix on the layer that owns the code.**
   - Use the worktree rules from `~/.copilot/skills/restack/SKILL.md`: never touch a branch checked out in a dirty or busy worktree.
   - First sync each local layer with origin as in restack step 2. Local branches can be stale.
   - Check out the owning branch, make the fix, and commit it with a lowercase, present-tense message such as `handles empty bulk selection`.
   - Run lint, type checks, and targeted tests for the package you touched.
   - For anything beyond a one-line fix, get a rubber-duck review of the diff before pushing.
6. **Propagate and push,** only when step 5 made commits.
   - For a stack, run `gh stack rebase --upstack --no-trunk` from the lowest changed layer, then `gh stack push`. Add `--remote origin` to both unless `remote.pushDefault` is set.
   - On exit 3, resolve the listed files, `git add` them, and run `gh stack rebase --continue`. Stop and report on any other non-zero exit.
   - For a single PR, run `git push`.
7. **Resolve threads in the Fix and Already fixed groups,** only after the push. For Already fixed threads, confirm the problem is gone on `origin/<branch>` first.
   ```bash
   gh api graphql -f query='mutation($id:ID!){ resolveReviewThread(input:{threadId:$id}){ thread{ id isResolved } } }' -f id=<thread-id>
   ```
   Leave declined threads unresolved. Run the step 2 query again to confirm that only the declined threads are still open.

## Report

Group by PR, in stack order. For each thread, give the comment link and one line:

- **Fixed:** the commit SHA, and what changed
- **Already fixed:** where the current code handles it
- **Declined:** the reason

End with the checks you ran and any threads from people that are still open.

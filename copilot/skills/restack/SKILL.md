---
name: restack
description: Resolve conflicts in a pull request stack, rebase every layer, and push. Run it yourself with a PR URL or number, or with no argument for the stack checked out in the current directory.
disable-model-invocation: true
---

# Restack

Target: `$ARGUMENTS`. When it is empty, use the stack checked out in the current directory.

Running this skill is the user's permission to rebase the branches in this one stack and push them with `--force-with-lease`. It does not cover other branches, merging, marking PRs ready, requesting reviews, or posting anything.

## Rules

- Never stash, reset, or check out over work in progress. Git checks out a branch in only one worktree, and `gh stack rebase` updates only clean owning worktrees.
  - If a stack branch is checked out in a worktree that has uncommitted changes or is in use by another session, stop and report which branch and path.
  - If the current checkout has unrelated work on another branch, run the stack commands from a separate worktree.
- Resolve every conflict. Do not stop with layers left conflicting.
- Keep both sides of every conflict unless one side is obsolete. Never drop a change silently; name every hunk you dropped in the report.
- If the repository has a `gh-stack` skill, load it for command details. Always use the non-interactive forms: `gh stack view --json`, never bare `gh stack view`.
- Continue only on exit 3 (conflict). On exit 7, a rebase is already in progress: inspect it, then continue or abort it. Stop and report on any other non-zero exit.

## Steps

1. **Find the stack.** Resolve the PR with `gh pr view <pr> --json number,headRefName,baseRefName,headRefOid,mergeable,mergeStateStatus`. Run `gh stack view --json` in the checkout that holds the branch, and list every layer with its branch and PR number. If no local stack holds it, run `gh stack checkout <pr>` from a clean worktree.
2. **Sync with origin.** Run `git fetch origin`. For each layer, compare the local branch with `origin/<branch>` and with the PR `headRefOid`. Local branches can be stale copies with the same commit subjects.
   - Local behind origin with no commits of its own: move it with `git branch -f <branch> origin/<branch>`, or `git reset --hard origin/<branch>` when it is checked out in your worktree.
   - Local has commits that origin does not: stop and report them. Do not overwrite unpushed work.
3. **Record the baseline.** After step 2, record each layer's base and head SHA. These are the "old" values for the range-diff check in step 6.
4. **Rebase the whole stack.** Run `gh stack rebase` from the stack, with `--remote origin` unless `remote.pushDefault` is set. It fetches, rebases the bottom layer onto trunk, cascades upward, and replays squash-merged parents correctly. On exit 3, resolve the listed files at the reported path, `git add` them, and run `gh stack rebase --continue`. `git rerere` replays resolutions you already made.
5. **Confirm the trunk base.** GitHub checks every layer for conflicts against trunk, not only against its parent. Check that `git merge-base --is-ancestor origin/<trunk> <bottom-branch>` succeeds. Trunk is `main` in github-ui and `master` in github/github. If it fails because the bottom was rebased onto a stale local trunk, rebase the bottom branch onto `origin/<trunk>` with plain git, then run `gh stack rebase --upstack --no-trunk` from the bottom branch.
6. **Check the result.** For each layer, run `git range-diff <old-base>..<old-head> <new-base>..<new-head>`. Commits should match (`=`) or differ only in conflict resolutions. Then run lint, type checks, and targeted tests for the files where you resolved conflicts, using the repository's own commands.
7. **Push.** Run `gh stack push`, adding `--remote origin` unless `remote.pushDefault` is set. If it fails with an authentication error while pushing to another repository from this Codespace, retry with:
   ```bash
   env -u GITHUB_TOKEN GIT_CONFIG_COUNT=2 \
     GIT_CONFIG_KEY_0=credential.helper GIT_CONFIG_VALUE_0= \
     GIT_CONFIG_KEY_1=credential.helper 'GIT_CONFIG_VALUE_1=!gh auth git-credential' \
     gh stack push
   ```
8. **Confirm on GitHub.** For every PR, check that `gh pr view <n> --json mergeable,mergeStateStatus,baseRefName` shows `MERGEABLE` with the base unchanged. `UNKNOWN` means GitHub is still computing; check again after a minute. If `gh stack view --json` shows stale heads after a plain git rewrite, update each branch's `head` and `base` in the JSON under `.git/gh-stack`.

## Report

For each PR, in stack order:

- PR link and new head SHA
- Conflicts resolved: file, and what each side wanted
- Range-diff result
- Mergeable state

Also list anything you could not resolve, any unpushed local commits you found, and the checks you ran.

# Git workflow (solo or team)

The point: make code review a habit, even when you're the only developer. Mirrors how teams actually work.

## The flow

1. Start from up-to-date `main`: `git checkout main && git pull`.
2. Create a feature branch: `git checkout -b feat/short-description`.
3. Make small, focused commits with imperative-mood messages.
4. Push and open a PR: `git push -u origin <branch> && gh pr create --fill`.
5. Review your own diff in the GitHub UI as if a stranger wrote it.
6. Merge via the GitHub UI (squash by default). Delete the branch after merge.

## Branch naming

`<type>/<short-description>`

- `feat/` — new user-facing feature
- `fix/` — bug fix
- `chore/` — build, deps, tooling
- `docs/` — docs only
- `refactor/` — code change with no behavior change
- `test/` — adding or fixing tests
- `security/` — security-impacting change (high-priority review)

## PR description template

```
## What
<1-3 sentences>

## Why
<reason>

## How to test
<step-by-step + expected outcome>

## Follow-ups
<anything not in this PR>
```

## Rules of the road

- Never push to `main`.
- Never force-push to `main`.
- Never `--no-verify` to skip pre-commit hooks. Fix the underlying issue.
- Never commit `.env`. Check `git status` before every commit.
- Never commit secrets. If a secret leaks: rotate it FIRST, then deal with the git history.
- One PR = one logical change.
- Big change? Open it as a Draft PR early.

## When something goes wrong

- Committed to `main` by accident? Move commits to a branch:
  ```
  git branch feat/recover
  git reset --hard origin/main
  git checkout feat/recover
  git push -u origin feat/recover
  ```
- Committed a secret? Rotate the secret first. Then remove from history with `git filter-repo` or BFG, force-push, and consider the secret compromised forever.
- Bad merge? Don't force-push on a shared branch. Open a fix PR.

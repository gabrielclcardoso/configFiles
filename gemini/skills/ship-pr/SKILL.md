---
name: ship-pr
description: >-
  Run pre-ship verification, create a clean branch off the default branch if needed,
  commit explicit files, push, and open a GitHub pull request with minimal round-trips.
  Use when the user asks to commit, push, and open a PR or ship completed changes.
---

# Ship PR (Verify, Branch, Commit, Push & Open PR)

Ship completed changes cleanly while respecting repository safety rules and minimizing sequential sandbox/permission round-trips.

## Core Rules

1. **Explicit approval only:** Only push branches or open PRs when the user explicitly asks to ship, push, or open a PR.
2. **Never stage blindly:** Always `git add` explicit file paths—never `git add -A` or `git add .` when untracked local files (e.g., `docs/plans/*`, `.env`, `*.tfvars`, scratch artifacts) may exist.
3. **Atomic, logical commits (no artificial fragmentation):** If the working tree mixes genuinely distinct concerns (e.g., a bugfix + an unrelated refactor, or config cleanup + a new feature), split them into separate, self-contained commits. Keep a single cohesive slice in one commit. If changes belong to two different PRs, flag it and ask before bundling them.
4. **Conventional Commits:** Use `<type>: <imperative summary>` (`feat`, `fix`, `refactor`, `chore`, `docs`, `ci`, `test`), keep the subject ≤72 chars, and add a brief body explaining *why* when non-obvious.
5. **Respect hooks and pushed history:** Never pass `--no-verify` to skip pre-commit/secret hooks, and never `--amend` or force-push already-pushed commits unless explicitly asked.
6. **Batch local git writes:** Once `.git` write access is needed, chain the local branch/stage/commit steps cleanly instead of issuing 5 separate sequential git calls.

## Steps

### 1. Run Repo-Relevant Checks First (Sandboxed)

Inspect `AGENTS.md`, `Makefile`, `pyproject.toml`, or `.github/workflows/` to find the fast local checks for the touched files (e.g., `ruff`, `ty`/`pyright`, `pytest`, `terraform fmt -check`/`validate`, `bash -n`, `shellcheck`, `gitleaks`).

- If the exact same checks already passed in the immediately preceding turn with zero subsequent file edits, reuse those results instead of re-running them.
- If any check fails, fix it before committing.

### 2. Inspect Git & Hygiene State (Sandboxed)

Run one read-only check:

```bash
git status --short && git branch -vv && git diff --stat
```

Verify:
- No secrets, personal/account-specific values, local paths, or ephemeral plan files are in the files to be staged.
- Identify the repository's default branch (`main` or `master`) and whether the current branch is already a dedicated feature branch or needs a new branch off `origin/<default>`.

### 3. Branch, Stage & Commit

- If starting a new branch from the latest remote default branch, fetch first (`git fetch origin <default>`) and create the branch off `origin/<default>`.
- Chain the local write sequence cleanly in one command:

```bash
git checkout -b <type/short-slug> origin/<default> && git add <file1> <file2> ... && git commit -m "<conventional commit message>"
```

*(If already on the target feature branch, omit `git checkout -b` and run `git add <files> && git commit -m "..."`.)*

### 4. Push & Open PR

1. Push the branch:
   ```bash
   git push -u origin <branch>
   ```
2. Open the pull request with a concise summary and verification list:
   ```bash
   gh pr create --base <default> --head <branch> --title "<title>" --body "## Summary
   - ...

   ## Verification
   - ..."
   ```

*(If the repository uses a single trunk branch like `master` with no PR workflow, e.g., dotfiles, push directly to `<default>` only when explicitly requested and skip `gh pr create`.)*

### 5. Concise Handoff

Report:
- **Branch & commit SHA**
- **PR URL** (or push target)
- **Verification summary** (pass/fail per check)
- **Manual prerequisites** (if any out-of-band GitHub/GCP/CI steps are needed before or after merge)

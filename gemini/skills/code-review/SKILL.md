---
name: code-review
description: >-
  Run a bounded, two-lens clean-context review (Contracts & Bugs vs. Simplicity & YAGNI)
  on uncommitted or branch changes before committing or opening a PR. Use when the user asks
  to validate, audit, or review changes before committing or opening a PR, or after
  implementing a milestone slice.
---

# Code Review (Two-Lens Bounded Review)

Validate a milestone slice using two opposing read-only reviewers in parallel, reconcile their findings once, pause for user approval, and apply a single bounded fix pass. Never run an unbounded "loop until 0 errors" review cycle.

## Steps

### 1. Discover & Run Mechanical Checks First

Inspect `AGENTS.md`, CI workflows (e.g. `.github/workflows/`), and project manifests (`pyproject.toml`, `package.json`, `Makefile`, `Cargo.toml`, `go.mod`, etc.) to identify the deterministic checks applicable to the files touched (linters, formatters, type checkers, unit tests, IaC/workflow validators, secret scanners).

- Run the applicable checks. If identical checks already passed in the immediately preceding turn with zero subsequent file edits, reuse those results instead of re-running them.
- If any check fails, fix the failure before spawning reviewers.
- Capture a brief summary of (a) exact checks run + pass/fail status and (b) the changed and untracked file list (`git status --short` / `git diff --stat`) to pass into Step 2.

### 2. Spawn Two Parallel Clean-Context Reviewers (Read-Only)

Invoke both subagents **in parallel** using `invoke_subagent` with `TypeName: "research"` and `Workspace: "inherit"`:

- **Reviewer A (`Contracts & Bugs Reviewer`):** `Model: "Gemini Neon (Medium)"` by default (use `"inherit"` only when the diff touches security/IAM, concurrency, or subtle math/crypto).
- **Reviewer B (`Simplicity & YAGNI Reviewer`):** `Model: "Gemini Helium (High)"` (or `"flash"` if `Gemini Helium (High)` is unavailable).

Both prompts must:

- Explicitly forbid editing, creating, or deleting files, committing, or pushing.
- Include Step 1's verification summary and the exact changed/untracked file list so reviewers do **not** re-run already-passing linters or probe missing host binaries.

1. **Reviewer A — `Contracts & Bugs Reviewer`**
   - Audit `git status` and the relevant diff (`git diff`, `git diff main...HEAD`, and/or new files) against the repo's `AGENTS.md`, ADRs, and relevant docs.
   - Check secret, privacy, and open-source hygiene across tracked **and** untracked files: zero credentials, personal/account-specific values, high-entropy literals, or local machine paths (e.g. `file:///home/...`) leaking into committed or soon-to-be-committed files.
   - Look for genuine runtime bugs, broken data/API/CLI/IaC contracts, and missing failure isolation.
   - Classify each finding strictly as **Critical**, **Major**, or **Minor** (only **Critical** and **Major** are blocking).
   - **Research budget:** Only use `search_web` for unverified external API, CLI, IAM, or IaC contracts — max 1–2 targeted queries per contract, setting `domain` to official documentation whenever possible. Do not loop on repetitive queries.
   - Explicitly instruct Reviewer A **not** to invent theoretical edge cases on trusted internal inputs and **not** to ask for tests that only verify stdlib behavior.

2. **Reviewer B — `Simplicity & YAGNI Reviewer`**
   - Audit the same diff across **all** touched file types (application code, IaC, CI YAML, shell scripts, and tests) for overengineering, redundant abstractions/classes/files, unused parameters or re-exports, duplicated validation boilerplate, defensive paranoia on trusted internal inputs, and bloated or synthetic tests.
   - Propose concrete deletions and consolidations with file paths, line references, and estimated LOC savings.
   - Flag any validation or test that contradicts project boundaries documented in `AGENTS.md` or ADRs.

Wait for both subagents to finish before moving on.

### 3. Reconcile & Pause for Approval

Do **not** edit any repository files yet. Before presenting your recommendation, independently verify any disagreement between Reviewer A and Reviewer B against official docs or the codebase so simplification cuts never introduce subtle regressions.

Present one concise summary containing:

1. **Mechanical check status** (pass/fail per command).
2. **Blocking defects** (**Critical** & **Major** from Reviewer A; omit or collapse Minor/Suggestions unless high-impact for correctness, security, or cost).
3. **Simplification cuts** (concrete deletions/consolidations from Reviewer B with estimated LOC savings).
4. **Tensions resolved** — explicitly call out any place where the two lenses disagree (for example, _"Reviewer B suggests deleting X, but official docs require it for Y — keeping X"_).

Ask the user to confirm which items to apply before editing.

### 4. Single Bounded Fix Pass, Verify & Human Handoff

Once the user approves:

1. Apply all approved fixes and simplifications in **one pass** (updating any affected ADRs/docs in the same pass).
2. Re-run all applicable mechanical checks from Step 1.
3. If runtime code changed, run **one** real end-to-end smoke check (if applicable and safe).
4. Present a concise handoff report and **stop** (do **not** launch another review loop unless the user explicitly asks):
   - **Before/after line counts** (by area/file) and verification results.
   - **Human review map (3–5 bullets):** Which tracked files/sections matter most to inspect first, explicitly distinguishing tracked PR changes from any untracked local files.
   - **Manual prerequisites (when relevant):** Any out-of-band cloud, secret, or CI/repository configuration required **before opening** vs. **before merging** the PR.

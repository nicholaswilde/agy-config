---
name: verify-pr
description: >-
  Audit, test, and verify whether a PR is ready to merge into the base branch without merging or modifying the PR. PR number passed as argument.
  Trigger: /verify-pr, /check-pr, "verify pr", "check pr", "test pr", "can we merge pr", "is pr ready to merge".
---

# Verify PR Skill

Audit an open pull request, run local tests and quality gates inside an isolated temporary worktree, inspect CI checks and diff safety, and report a clear merge-readiness verdict without modifying the active workspace or merging the PR.

## Safety Invariant

> [!CAUTION]
> **READ-ONLY VERIFICATION: SHALL NOT MERGE, PUSH, OR MODIFY ACTIVE WORKSPACE**
>
> - Never run `gh pr merge`, push commits, or merge into the base branch.
> - Never switch branches or edit files in the user's active working tree.
> - Run all local builds/tests inside an isolated detached `git worktree`, and always remove it before finishing.
> - Never copy `.env` or secret files into the temporary worktree; keep production/live-service env vars unset.

## Inputs

- `<pr_number>` (Required): Numeric PR identifier (e.g. `27`).
  - Passed via slash command: `/verify-pr 27` or `/check-pr 27`.
- `[repo_path]` (Optional): Local repository path. Defaults to current directory (`pwd`).
- `[--simulate-merge]` (Optional): Merge `origin/<base_branch>` into the detached worktree before running local checks when the PR base lags behind remote base.

## Tool Hygiene

- Pipe all GitHub CLI commands to `cat`: `rtk gh <command> | cat`.
- Prefix shell commands with `rtk` where subcommands exist (`rtk git`, `rtk rg`, `rtk test`, `rtk err`).
- Keep diffs and logs bounded; report exact counts and commands observed.

## Protocol

### 1. Resolve Repo & PR Metadata

1. Resolve repository root:

   ```bash
   REPO_ROOT=$(git rev-parse --show-toplevel)
   ```

2. Fetch PR metadata, review state, and CI status rollup:

   ```bash
   rtk gh pr view "<pr_number>" \
     --json number,title,state,isDraft,mergeable,mergeStateStatus,baseRefName,headRefName,headRefOid,statusCheckRollup,reviewDecision,commits,files,body,url | cat
   ```

   - If `state != "OPEN"`, stop and report current state (`MERGED` or `CLOSED`).
   - Record `isDraft`, `mergeable`, `mergeStateStatus`, `reviewDecision`, and every CI check conclusion (`SUCCESS`, `FAILURE`, `PENDING`, `CANCELLED`, etc.).

3. Compare PR base commit against remote base branch and inspect comments:

   ```bash
   rtk gh api "repos/{owner}/{repo}/pulls/<pr_number>" \
     --jq '{base_sha: .base.sha, head_sha: .head.sha, mergeable: .mergeable, mergeable_state: .mergeable_state}' | cat
   rtk gh pr view "<pr_number>" --comments | cat
   ```

### 2. Audit Diff & Scope

1. Inspect PR diff (`rtk gh pr diff "<pr_number>" | cat`) and check `.github/workflows/` to know required CI gates.
2. Verify:
   - Root cause correctness, edge cases, error handling, and public API/contract preservation.
   - No leaked secrets, credentials, `.env` files, or unintended artifacts (`no-secrets.md`).
   - No missed call sites or stale references elsewhere in the repo (`rtk rg`).
   - Adequate regression tests covering changed behavior.

### 3. Create Isolated Temporary Worktree

1. Fetch PR head ref and attach a detached worktree without altering local branches:

   ```bash
   REPO_NAME=$(basename "$REPO_ROOT")
   WT_DIR="/tmp/${REPO_NAME}-pr-<pr_number>"
   rtk git fetch origin "pull/<pr_number>/head"
   git worktree remove --force "$WT_DIR" 2>/dev/null || true
   git worktree add --detach "$WT_DIR" FETCH_HEAD
   git -C "$WT_DIR" rev-parse HEAD
   ```

2. Confirm `HEAD` in `$WT_DIR` matches `headRefOid` from Step 1.

3. If `--simulate-merge` is set (or `base_sha` lags behind `origin/<baseRefName>` and merge interaction needs proof):

   ```bash
   git -C "$WT_DIR" fetch origin "<baseRefName>"
   git -C "$WT_DIR" merge --no-edit "origin/<baseRefName>"
   ```

   If conflicts occur, abort merge, clean up worktree (Step 5), and report `Blocked (merge conflicts)` with conflicted file list.

### 4. Run Local Verification Gates in Worktree

Run checks inside `$WT_DIR` with production/live env vars unset (no `.env` copied). Detect project tooling and match CI gates:

- **Focused tests first**: Run new/modified test targets introduced by the PR.
- **Taskfile (`Taskfile.yml` / `Taskfile.yaml`)**: `task test`, `task test:ci`, `task lint`, `task fmt:check`, `task check`.
- **Rust / Cargo**: Reuse host build cache via `CARGO_TARGET_DIR="$REPO_ROOT/target"`; run `cargo fmt --all --check`, `cargo clippy --workspace --all-targets --all-features -- -D warnings`, `cargo test --locked` (or `--profile ci`), and `RUSTDOCFLAGS="-D warnings" cargo doc --no-deps --document-private-items --workspace`.
- **Python (`uv`)**: `rtk uv lock --check`, `rtk uv run pytest`, `rtk uv run ruff check .`, `rtk uv run mypy .`.
- **Node / TypeScript**: `npm test` / `pnpm test`, lint, typecheck.
- **Go**: `go test ./...`, `golangci-lint run`.
- **PlatformIO**: `pio test -e native`, `pio run`.
- **Docs & Configs** (when touched): `rtk rumdl check <changed_md>`, `yamllint-rs <changed_yaml>`, `rtk taplo lint <changed_toml>`. Clearly separate CI-gated failures from advisory lint warnings.

### 5. Clean Up Temporary Worktree (Mandatory)

Always remove `$WT_DIR` (even when tests fail) and verify active workspace integrity:

```bash
git worktree remove --force "$WT_DIR"
rtk git status
```

Confirm original branch and working tree remain untouched.

### 6. Terse Merge-Readiness Verdict

Emit concise report:

- **Verdict**: `Ready to merge`, `Ready with minor notes`, or `Blocked (do not merge)` — with concrete blockers if blocked.
- **Local Verification**: Exact commands run and observed counts (passed/failed/ignored; note opt-in/guarded tests not executed).
- **GitHub Status**: PR state, draft flag, `mergeable`/`mergeStateStatus`, base vs `origin/<base>`, review decision, and CI check summary.
- **Diff Audit**: Key changes, test coverage, and any non-blocking or blocking risks.
- **Hygiene Confirmation**: Temporary worktree removed, active branch untouched, PR NOT merged.

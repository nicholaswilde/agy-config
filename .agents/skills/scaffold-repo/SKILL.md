---
name: scaffold-repo
description: >-
  Process a scaffold Markdown file from scaffolds/ to init, verify, commit, and publish a repo. Takes file path or name as input.
  Trigger: /scaffold-repo, /run-scaffold, "scaffold repo <file>", "run scaffold <file>", "process scaffold <file>".
---

# Scaffold Repo Skill

Processes a scaffold Markdown file (bootstrap script or architectural spec), creates target repository, verifies build/test gates, commits, and optionally publishes to GitHub with default settings.

## Inputs

- **`<scaffold_file>`** (Required): Path or name of scaffold Markdown spec.
  - Accepts absolute path, repo-relative path (`scaffolds/<name>.md`), or bare name (`<name>` / `<name>.md` -> resolves to `scaffolds/<name>.md`).
  - If omitted or file not found: list available `scaffolds/*.md` and ask user before proceeding.
- **`[target_dir]`** (Optional): Destination directory for new repo. Defaults to `/home/nicholas/git/nicholaswilde/<repo_name>` derived from spec title or filename.
- **`[--no-publish]`** (Optional): Skip GitHub repository creation and push even when spec includes publish steps.

## Protocol

### 1. Resolve & Inspect Spec

1. Resolve `<scaffold_file>` to absolute path and read full contents verbatim.
2. Never pipe raw Markdown blocks blindly into `bash`; check for mangled/nested code fences, merged lines, or stale filenames.
3. Extract:
   - `<repo_name>` and `<github_owner>` (default: `nicholaswilde`).
   - `<target_dir>` (default: `/home/nicholas/git/nicholaswilde/<repo_name>`).
   - Spec style: one-shot bootstrap script vs. architectural/reference-repo spec.
   - Any read-only reference repositories listed (inspect local copies under `/home/nicholas/git/nicholaswilde/` first).

### 2. Preflight Checks (Read-Only)

1. Check `<target_dir>` does not already contain conflicting files; stop and ask before overwriting.
2. Check remote existence: `rtk gh repo view <owner>/<repo> | cat`.
3. Probe required and optional toolchain binaries referenced by spec (`git`, `task`, `gh`, `bun`, `uv`, `cargo`, `kicad-cli`, etc.).

### 3. Initialize & Materialize Files

1. Leave `agy-config` untouched.
2. Create `<target_dir>` and initialize git on `main` (`git init -b main`).
3. Run upstream init CLIs non-interactively (`-y` / `--yes`); inspect generated files and remove conflicting starter files or empty agent directories (e.g., stray `.claude/`).
4. Write all directories and files from spec cleanly:
   - Create empty `.gitkeep` in empty git-tracked folders.
   - Avoid duplicate `.gitignore` entries when appending.
   - Include `.github/FUNDING.yml` (`github: <owner>`) for GitHub repos.
   - When symlinking global rules from `agy-config` into `.agents/rules/`, skip `context-mode-rules.md` and wire `context-mode` in `AGENTS.md` to `ServerName: "context-mode_context-mode"`.

### 4. Fix Common Spec Pitfalls

Apply minimal fixes where spec content conflicts with real toolchain behavior:

- Quote YAML values containing colons in `Taskfile.yml` (e.g., `desc: "Usage: ..."`).
- Replace go-task `preconditions:` for optional local tools (e.g., `kicad-cli`) with inline shell check that logs skip message and exits `0` so `task verify` passes locally.
- Use non-interactive flags for skill/package installers (e.g., `npx -y skills add ... -p -a antigravity -y`).
- Add missing type packages (e.g., `@types/bun`) or lockfiles (`bun.lock`, `uv.lock`, `Cargo.lock`) required by CI `--frozen` / `--frozen-lockfile` steps.
- Verify hardcoded artifact paths in `Taskfile.yml` and `AGENTS.md` match actual build output paths under `dist/` or `target/`.

### 5. Setup & Verify

1. Run setup command (e.g., `task setup`, `uv sync`, `cargo fetch`).
2. Run all spec verification gates: typecheck, unit/integration tests, full build, linters/formatters, artifact checks, and `task verify` if defined.
3. Fix minimal root-cause issues and re-run failing checks (stop and ask user if stuck after two attempts or spec assumption breaks).
4. Clean generated build outputs (e.g., `task clean`) once artifact paths are verified.

### 6. Commit & Publish

1. Inspect `rtk git status` in `<target_dir>`:
   - Confirm no secrets, `.env`, private keys, `node_modules/`, `dist/`, or stray agent dirs.
   - Confirm required lockfiles are untracked-ready to stage.
2. Stage explicit paths (never blind `git add .` with untracked sensitive files) and inspect `rtk git diff --staged --stat`.
3. Commit with Conventional Commit message: `chore: scaffold <repo_name> repo`.
4. Unless `--no-publish` passed or spec omits publishing:
   - Create and push repo (`--public` unless spec specifies `--private`):

     ```bash
     rtk gh repo create <owner>/<repo> --public --source=. --push | cat
     ```

   - Apply default GitHub settings:

     ```bash
     rtk gh repo edit <owner>/<repo> --enable-wiki=false --delete-branch-on-merge | cat
     rtk gh api repos/<owner>/<repo> --jq '{has_wiki, delete_branch_on_merge}' | cat
     ```

   - Confirm API returns `has_wiki: false` and `delete_branch_on_merge: true`.

   - Remind user to check **Settings -> Features -> Sponsorships** in GitHub UI if Sponsor button does not appear automatically.

### 7. Report

Summarize concisely:

- Created repo path and GitHub URL (if published).
- Verification results (commands run + pass/fail/skip status).
- Any deviations or fixes made relative to `<scaffold_file>`.

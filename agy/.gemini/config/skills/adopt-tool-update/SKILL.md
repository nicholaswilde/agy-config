---
name: adopt-tool-update
description: >-
  Evaluate a tool's new features and bug fixes, simplify current repo configs, scripts,
  workflows, and skills to adopt them, and report new bugs or feature recommendations.
  Trigger: /adopt-tool-update, /adopt-tool, "adopt <tool> update", "evaluate <tool> update",
  "simplify for <tool>".
---

# Adopt Tool Update

Evaluate an updated CLI tool or dependency's new features, bug fixes, and breaking/strictness changes; simplify the current repository's configs, scripts, workflows, tests, and skills to adopt them; and report verified bugs and feature recommendations.

## Input

- **`<tool>`** (required): CLI binary, package, or repository name (e.g., `cook-docs`, `mdfm`, `rumdl`, `enstow`, `taplo`, `zensical`).
- **`<from_version>` / `<to_version>`** (optional): Override auto-detected version range.
- **`<owner/repo>`** (optional): Override auto-detected upstream repository for release notes, git diffs, or issue reporting.

## Guardrails

- **Context Hygiene:** Run `--help`, changelog diffs, and `--json` outputs inside `ctx_execute` (`language: "shell"`); print only relevant summaries, counts, and matched lines.
- **Non-Interactive `gh`:** Pipe every `gh` command to `cat` (`rtk gh ... | cat`).
- **Smoke-Test Before Adopting:** Test candidate features and fixes non-destructively (temp directory or `--dry-run`) before editing repo files. Never adopt features that fail live testing or corrupt existing data.
- **Keep Narrower Helpers:** Preserve existing scripts/workarounds when the tool's new feature covers only a subset of repo requirements, and document why.
- **Config Placement:** When editing TOML/YAML configs, place top-level scalar keys above `[table]` headers and validate with the appropriate linter (`taplo`, `yamllint-rs`, `mdfm`).
- **Explicit Issue Filing:** Never create upstream GitHub issues automatically. Report findings first and offer to file them after user confirmation.

## Protocol

### 1. Inspect Tool & Changelog (Read-Only)

1. Check installed version and CLI surface:
   - `which <tool>` and `<tool> --version`.
   - `<tool> --help` and `--help` for new/relevant subcommands.
2. Detect the currently adopted version in the current repo:
   - Check `.github/workflows/`, `Taskfile.*`, `pyproject.toml`, `Cargo.toml`, `package.json`, `AGENTS.md`, and recent `git log --grep="<tool>"`.
3. Inspect upstream changes from `<from_version>` to `<to_version>`:
   - Prefer a local clone (`~/git/<owner>/<tool>`) first: `git log --oneline`, tags, `git diff <old>..<new>` on docs, example configs, CLI definitions, and source files.
   - Fall back to `rtk gh release list/view --repo <owner/repo> | cat`, then `ctx7` or `ctx_index` + `ctx_search`.
4. Catalog every:
   - New feature, subcommand, CLI flag, config key, and template helper.
   - Bug fix that removes a repo workaround or fallback.
   - New warning, diagnostic rule, or strictness change (especially anything that could break CI).

### 2. Inventory Current Repo Usage

Search the repository with `rg` for `<tool>`, its config filenames, version pins, wrapper scripts, and fallback helpers across:

- Tool config files (e.g., `.<tool>.toml`, `pyproject.toml`).
- `scripts/` (wrappers, post-processors, fallbacks, duplicate-logic utilities).
- `Taskfile.yml` / `Taskfile.yaml` / `Makefile`.
- `.github/workflows/`.
- Tests covering `<tool>` integration.
- `AGENTS.md`, `README.md`, `docs/`, and `.agents/skills/` (note mirrored `<name>/SKILL.md` + `<name>.md` pairs so both stay synced).

Map each upstream change to one action: **delete** (obsolete script/fallback), **simplify** (tighter wrapper/task/CI), **adopt** (new config/flag/subcommand), **bump** (version pin only), or **skip** (scope gap or bug).

### 3. Live Smoke-Test & Bug Hunt (Non-Destructive)

Exercise every candidate feature/fix against representative repo files in a temp directory or with `--dry-run`:

- **Clean CI simulation:** Strip optional helper binaries from `PATH` when testing `--strict` or `doctor`-style checks to catch new missing-tool warnings before CI fails.
- **Edge cases:** Check formatting/comment preservation, slug or title mismatches, dry-run vs apply parity, exit codes, JSON output shape, and recovery/fallback behavior on malformed inputs.
- **Record gaps:** Log any reproducible bugs (with minimal repro, actual vs expected) and ergonomic/feature gaps separately from repo edits.

### 4. Apply Simplifications Surgically

1. Update tool config files and validate syntax/formatting immediately.
2. Delete obsolete scripts/fallbacks replaced by native features; tighten remaining wrappers and update version comments.
3. Update `Taskfile.*` tasks and bump version pins + flags in `.github/workflows/`.
4. Add regression tests for each newly adopted feature/fix.
5. Update `AGENTS.md`, `scripts/README.md` (or equivalent registry), and affected skills (both `<name>/SKILL.md` and `<name>.md` when paired).

### 5. Verify End-to-End

- Run config linters (`taplo fmt --check && taplo lint`, `yamllint-rs`, `mdfm`, `shuck`, `rumdl` as applicable).
- Run `<tool>` health/validation checks (including clean-`PATH` CI simulation if applicable) and dry-runs for new tasks.
- Run affected unit/integration tests and changed-file linters.
- Search with `rg` to confirm zero stale references to deleted scripts, removed functions, or old version pins.

### 6. Report & Recommend

Deliver a terse structured report with:

- **Changes:** Simplified/updated/deleted files with clickable links and short reasons.
- **Kept As-Is:** Workarounds/helpers deliberately preserved (with reason) and skipped features (with blocker).
- **Verification:** Exact commands run, counts, and exit status (flag pre-existing unrelated failures separately).
- **Verified Bugs in `<tool>`:** Version, minimal repro, actual vs expected behavior.
- **Feature / Ergonomics Recommendations:** Concrete CLI/config proposals grounded in friction hit during adoption.
- **Bonus Repo Findings:** Any pre-existing issues surfaced by stricter diagnostics, plus an offer to fix them.
- **Next Step:** Offer to file verified bugs and feature recommendations as GitHub issues in `<owner/repo>`.

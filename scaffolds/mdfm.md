# Scaffold `mdfm` — Rust CLI for Markdown Frontmatter

Create a new Rust CLI repository named `mdfm` (`jq` for Markdown frontmatter: querying, mutating, deleting, and validating YAML and TOML frontmatter across Markdown files without modifying the Markdown body or line endings).

## 0. Reference Repository & Shape (Inspect First)

Before creating any files, inspect `/home/nicholas/git/nicholaswilde/tfa` and mirror its exact repository shape, conventions, and tooling—adapting names, descriptions, and domain modules for `mdfm`:

- **Project layout & dotfiles:** Match the directory structure, `.gitignore`, `LICENSE`, `README.md` structure, and any formatter/linter configs (`rustfmt.toml`, `clippy.toml`, `.editorconfig`, etc.) present in `tfa`.
- **`Cargo.toml` conventions:** Match the Rust edition, `[package]` metadata style, `[profile.release]`, `[lints]`, and distribution metadata (`cargo-dist`, `cargo-deb`, Homebrew tap, etc.).
- **Module & architecture patterns:** Match how `tfa` separates `src/main.rs`, `src/lib.rs`, CLI parsing, layered configuration precedence, error types, and subcommand dispatch.
- **`Taskfile.yml` & CI workflows:** Copy and adapt `tfa`'s exact `Taskfile.yml` tasks (keeping 2-space indentation) and `.github/workflows/` files (`ci.yml`, `release.yml`, etc.) for `mdfm`.

Where any detail below overlaps with `tfa`'s conventions, **prefer `tfa`'s exact structure and naming**.

## 1. Domain Modules & Layout

Following `tfa`'s layout, organize `mdfm`'s domain logic into:

- `src/commands/` — subcommand handlers:
  - `get.rs` — query frontmatter keys (dot-path support)
  - `set.rs` — mutate/add keys (supports `--dry-run`)
  - `del.rs` — remove keys (supports `--dry-run`)
  - `check.rs` — validate frontmatter against a JSON Schema
- `src/frontmatter/` — core frontmatter engine:
  - `mod.rs` — byte-exact splitter, renderer, and `FrontmatterData` enum
  - `yaml.rs` — YAML dot-path get/set/del helpers
  - `toml.rs` — lossless TOML dot-path get/set/del via `toml_edit`
  - `filter.rs` — `--where` expression evaluator
- `tests/` — fixture `.md` files (`tests/fixtures/`) and end-to-end CLI tests (`tests/cli.rs`)

## 2. Dependencies (`Cargo.toml`)

Use pure-Rust crates aligned with `tfa`'s existing crate choices where applicable (e.g. `clap`, `thiserror`, `anyhow`, config/directory crates), plus:

- **File walking:** `ignore` (respects `.gitignore` automatically; filter to `.md` / `.markdown`)
- **Frontmatter:** `toml_edit`, `toml`, `serde` (`derive`), `serde_json`, `serde_yaml_ng`
- **Validation:** `jsonschema`
- **Output:** `comfy-table`, `owo-colors` (or match whatever table/color crates `tfa` uses)
- **Dev/Testing:** `assert_cmd`, `predicates`, `tempfile`

## 3. CLI Interface

Implement the following global flags and subcommands:

- **Global flags:**
  - `--format <yaml|toml>` (env: `MDFM_FORMAT`, default: `yaml` when creating new frontmatter)
  - `--output <table|json|plain>` (env: `MDFM_OUTPUT`, default: `table`)
  - `--where <EXPR>` (optional filter, e.g. `draft == true`, `author.name == "Nick"`, `tags contains "rust"`)
  - `--config <PATH>` (optional explicit config file override)
- **Subcommands:**
  - `mdfm get <KEY> [PATHS...]` — print the value at `<KEY>` (supports dot paths like `author.name`) for matching `.md` files (defaults to `.`).
  - `mdfm set <KEY=VALUE>... [PATHS...] [--dry-run]` — update or insert keys (parsing booleans, integers, floats, JSON arrays/objects, or falling back to strings). If a file has no frontmatter, create it using `default_format`.
  - `mdfm del <KEY>... [PATHS...] [--dry-run]` — delete keys from frontmatter.
  - `mdfm check [PATHS...] [--schema <PATH>]` — validate each file's frontmatter against a JSON Schema (env: `MDFM_SCHEMA`), printing clear file-level validation errors and returning a non-zero exit code on failure.

## 4. Layered Configuration

Mirror `tfa`'s layered config precedence (CLI flags > `MDFM_*` env vars > project-local `.mdfm.toml` > user global config > defaults) with support for:

```toml
default_format = "yaml"
output = "table"
schema = ".mdfm-schema.json"
ignore = []
```

## 5. Byte-Exact Frontmatter Engine (`src/frontmatter/mod.rs`)

Implement a zero-copy byte-offset splitter and renderer that **never** uses `str::lines()` to reconstruct the Markdown body:

- Detect and preserve leading UTF-8 BOM (`\u{FEFF}`).
- Detect and preserve original line endings (`LineEnding::Lf` vs `LineEnding::Crlf`).
- Detect `---` (YAML, closed by `---` or `...`) and `+++` (TOML, closed by `+++`), ignoring trailing spaces/tabs on delimiter lines.
- If an opening `---` has no closing delimiter (e.g., a Markdown horizontal rule), treat the entire file as `body` with `frontmatter: None`.
- Handle empty frontmatter blocks (`---\n---\n`) as an empty mapping without erroring.
- On `render()`, normalize only the serialized frontmatter lines to the file's original `LineEnding`, preserve the original closing delimiter (`---` vs `...`) and whether a newline followed it, and append the untouched `body` slice verbatim.
- Wrap `toml_edit::DocumentMut` and `serde_yaml_ng::Mapping` behind a unified `FrontmatterData` enum with `parse()`, `get()`, `set()`, `del()`, `to_json_value()`, and `serialize()` methods.

## 6. Tests & Verification

1. Add unit tests in `src/frontmatter/mod.rs` covering:
   - YAML (`---`/`---` and `---`/`...`) and TOML (`+++`/`+++`) round-trips
   - `CRLF` preservation without introducing bare `\n`
   - UTF-8 BOM preservation
   - Empty frontmatter blocks
   - Unclosed `---` horizontal rules treated as body-only
   - Lossless TOML comment/order preservation via `toml_edit`
2. Add fixture files under `tests/fixtures/` and black-box CLI integration tests in `tests/cli.rs` covering `get`, `set` (including `--dry-run` and body-untouched verification), `del`, `check`, and `--where`.
3. Before finishing, run the project's `Taskfile.yml` check task (and verify `cargo fmt --all -- --check`, `cargo clippy --all-targets --all-features -- -D warnings`, and `cargo test` all pass with zero warnings).

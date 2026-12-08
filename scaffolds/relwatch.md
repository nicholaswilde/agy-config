# Scaffold `relwatch` — Rust CLI for Release & Version Tracking

Create a new Rust CLI repository named `relwatch` (declarative, concurrent
release and version checker: comparing installed versions of local developer
tools, SSH/Proxmox LXC apps, HTTP endpoints, and Docker Compose images against
upstream GitHub releases, tags, commits, notifications, and OCI registries).

## 0. Reference Repository & Shape (Inspect First)

Before creating any files, inspect `/home/nicholas/git/nicholaswilde/tfa` and
mirror its exact repository shape, conventions, and tooling—adapting names,
descriptions, and domain modules for `relwatch`:

- **Project layout & dotfiles:** Match the directory structure, `.gitignore`,
  `LICENSE`, `build.rs`, `.env.example`, `.rumdl.toml`, `zensical.toml`,
  `llms.txt`, `llms-full.txt`, `docs/*.md` (`README.md`, `index.md`,
  `installation.md`, `usage.md`, `configuration.md`, `about.md`, `security.md`,
  `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`), `assets/`, `completions/`,
  `AGENTS.md`, `.agents/rules/` global symlinks plus `relwatch-project.md`, and
  `.agents/skills/{release,release-summary}/SKILL.md`.
- **`Cargo.toml` conventions:** Match the Rust `2021` edition, `[lib]` +
  `[[bin]]`, `[package]` metadata style, size-optimized `[profile.release]`
  (`opt-level = "z"`, `lto = true`, `codegen-units = 1`, `panic = "abort"`,
  `strip = true`), `[profile.ci]`, `[package.metadata.deb]`, and `self_update`
  (`ureq` + `rustls`).
- **Module & architecture patterns:** Match how `tfa` separates `src/main.rs`,
  `src/lib.rs`, `src/cli.rs`, `src/config.rs`, `src/completions.rs`,
  `src/update.rs`, `src/doctor.rs`, layered configuration precedence,
  `thiserror`/`anyhow` error types, and subcommand dispatch.
- **`Taskfile.yml`, scripts & CI workflows:** Copy and adapt `tfa`'s exact
  `Taskfile.yml` tasks (2-space indentation; `check`, `fmt`, `lint`, `clippy`,
  `test`, `build:{amd64,arm64,armv7,armv6}`, `completions`, `coverage`,
  `release`), `scripts/release.sh`, `scripts/release_summary.py`, and
  `.github/workflows/` (`ci.yml`, `release.yml` with `publish-release` before
  `update-homebrew-tap`/`update-scoop-bucket`, `docs.yml` with split `build`
  and `deploy` jobs), plus `.github/CODEOWNERS`, `.github/FUNDING.yml`, and
  `.github/ISSUE_TEMPLATE/`.
- **Cross-compiled integration tests (`cross`):** Guard child-binary execution
  (`Command::new(env!("CARGO_BIN_EXE_relwatch"))`) with a `--version` preflight
  check for QEMU/cross targets and keep CLI flag coverage in in-process
  `Cli::try_parse_from` unit tests.

Where any detail below overlaps with `tfa`'s conventions, **prefer `tfa`'s
exact structure and naming**.

## 1. Domain Modules & Layout

Following `tfa`'s layout, organize `relwatch`'s domain logic into:

- `src/cli.rs` — `clap` derive CLI parser, global flags, subcommands, and
  `Cli::try_parse_from` unit tests
- `src/config.rs` — layered config loader and `.relwatch.toml` target schema
- `src/error.rs` — domain error enum via `thiserror` and exit-code mapping
- `src/version.rs` — version normalization, SemVer/dotted-numeric/commit-SHA
  comparison, and regex extraction
- `src/output.rs` — unified `table`, `json`, `markdown`, and `plain` formatters
- `src/commands/` — subcommand handlers:
  - `check.rs` — concurrent installed-vs-upstream version checks across
    configured targets
  - `notify.rs` — GitHub release notification matching against installed targets
  - `compose.rs` — recursive Docker Compose image extraction, floating-tag
    detection, and OCI tag checks
  - `list.rs` — list configured targets with filters
  - `init.rs` — scaffold a starter `.relwatch.toml`
  - `doctor.rs` — verify `ssh`, `gh`, `pvectl`, token availability, and config
    validity
  - `completions.rs` — generate shell completions (`bash`, `zsh`, `fish`,
    `powershell`, `elvish`)
  - `update.rs` — self-update via `self_update`
- `src/probe/` — installed-version probes:
  - `mod.rs` — `Probe` trait and `InstalledVersion` result struct
  - `local.rs` — local CLI binary (`--version`, `-V`, custom args) plus
    `uv tool` and Homebrew detection
  - `ssh.rs` — SSH commands and Proxmox `pct exec <vmid>` over SSH (with
    optional `pvectl exec` delegation)
  - `http.rs` — HTTP/HTML/JSON endpoint scraping via regex or JSON pointer
  - `compose.rs` — recursive `compose.yaml` / `docker-compose.yml` image
    extractor respecting `.gitignore`
- `src/upstream/` — upstream release providers:
  - `mod.rs` — `Upstream` trait and `UpstreamRelease` result struct
  - `github.rs` — GitHub REST API (latest release, latest tag, default-branch
    commit SHA, notifications API) with auth fallback (`RELWATCH_GITHUB_TOKEN` >
    `GITHUB_TOKEN` > `gh auth token`)
  - `oci.rs` — OCI registry (Docker Hub, GHCR, LSCR, Quay) tag/digest lookup
- `tests/` — fixture files (`tests/fixtures/`) and black-box CLI tests
  (`tests/cli.rs`)

## 2. Dependencies (`Cargo.toml`)

Use pure-Rust crates aligned with `tfa`, `mdfm`, and `hbctl` where applicable
(`clap` with `derive`/`env`, `clap_complete`, `clap_mangen`, `anyhow`,
`thiserror`, `serde` with `derive`, `serde_json`, `serde_yaml_ng`, `toml`,
`directories`, `comfy-table`, `owo-colors` with `supports-colors`, `self_update`
with `ureq`/`rustls`/`progress-bar`/`github`/`archive-tar`/
`compression-tar-gz`/`archive-zip`/`compression-zip-deflate`/`checksums`), plus:

- **Async & Concurrency:** `tokio` (`rt-multi-thread`, `macros`, `process`,
  `time`, `sync`), `futures`
- **HTTP & URLs:** `reqwest` (`default-features = false`, `json`, `rustls-tls`),
  `url`
- **Parsing & Matching:** `regex`, `semver`, `ignore` (respects `.gitignore`
  when scanning compose files)
- **Dev/Testing:** `assert_cmd`, `predicates`, `tempfile`, `wiremock`

## 3. CLI Interface

Implement the following global flags and subcommands:

- **Global flags:**
  - `--config <PATH>` (env: `RELWATCH_CONFIG`, optional explicit config file
    override)
  - `--output <table|json|markdown|plain>` (env: `RELWATCH_OUTPUT`, default:
    `table`)
  - `--token <TOKEN>` (env: `RELWATCH_GITHUB_TOKEN`, fallback: `GITHUB_TOKEN`
    then `gh auth token`)
  - `--concurrency <N>` (env: `RELWATCH_CONCURRENCY`, default: `8`)
  - `--timeout <SECS>` (env: `RELWATCH_TIMEOUT`, default: `15`)
  - `--outdated-only` (show only targets that are outdated, floating, or
    errored)
  - `--fail-on-outdated` (exit with code `2` when outdated targets or floating
    compose tags are found)
- **Subcommands:**
  - `relwatch check [TARGETS...] [--group <NAME>] [--node <NODE>]` — check
    installed vs upstream versions for all or selected targets.
  - `relwatch notify [--all] [--group <NAME>] [--mark-read]` — fetch unread (or
    `--all`) GitHub release notifications, match them against configured
    targets, and compare against installed versions.
  - `relwatch compose [PATHS...] [--ignore-floating]` — scan `compose.yaml` /
    `docker-compose.yml` files under `PATHS` (defaults to `.`), detect floating
    tags (`latest`, unpinned), and check upstream OCI tags.
  - `relwatch list [--group <NAME>]` — print configured targets without
    executing probes or network calls.
  - `relwatch init [--force]` — write a starter `.relwatch.toml` in the current
    directory.
  - `relwatch doctor` — check token resolution, config schema, and external
    probe dependencies.
  - `relwatch completions <SHELL>` — print shell completions to stdout.
  - `relwatch update` — self-update `relwatch` from GitHub Releases.

## 4. Layered Configuration

Mirror `tfa`'s layered config precedence (CLI flags > `RELWATCH_*` env vars >
project-local `.relwatch.toml` > user global `~/.config/relwatch/config.toml` >
defaults):

```toml
[defaults]
output = "table"
concurrency = 8
timeout_secs = 15
pve_exec = "ssh-pct" # or "pvectl"

[[targets]]
name = "ripgrep"
group = "tools"
repo = "BurntSushi/ripgrep"
probe = "local"
bin = "rg"
upgrade_cmd = "brew upgrade ripgrep"

[[targets]]
name = "zensical"
group = "tools"
repo = "zensical/zensical"
probe = "local"
bin = "zensical"
upgrade_cmd = "uv tool upgrade zensical"

[[targets]]
name = "stirling-pdf"
group = "apps"
repo = "Stirling-Tools/Stirling-PDF"
probe = "pct"
node = "pve04"
vmid = 133
cmd = ["unzip", "-q", "-c", "/opt/Stirling-PDF/Stirling-PDF.jar", "META-INF/MANIFEST.MF"]
regex = 'Implementation-Version:\s*([^\r\n]+)'

[[targets]]
name = "localsend"
group = "apps"
repo = "localsend/web"
upstream = "commit"
probe = "pct"
node = "pve04"
vmid = 103
cmd = ["git", "-C", "/opt/localsend", "rev-parse", "--short", "HEAD"]

[[targets]]
name = "homepage"
group = "apps"
repo = "gethomepage/homepage"
probe = "http"
url = "http://192.168.1.47:3000"
regex = 'v?([0-9]+\.[0-9]+\.[0-9]+)'
[targets.fallback_probe]
probe = "pct"
node = "pve04"
vmid = 110
cmd = ["cat", "/opt/homepage_version.txt"]
regex = '([0-9.]+)'
```

## 5. Core Engine Requirements

- **Bounded async concurrency & timeouts:** Run probes and upstream lookups
  concurrently bounded by `tokio::sync::Semaphore` (`--concurrency`) and wrapped
  in `tokio::time::timeout` (`--timeout`).
- **Per-target fault isolation:** An unreachable SSH host, missing `pct` binary,
  HTTP timeout, or missing local binary records an `Error` status with a concise
  reason on that row without aborting other targets.
- **Deduplicated upstream queries:** Cache upstream lookups per run keyed by
  `(provider, repo, upstream_mode)` so multiple targets tracking the same
  `owner/repo` issue only one GitHub/OCI request.
- **Version normalization & comparison (`src/version.rs`):** Strip leading
  `v`/`V` and tag prefixes (e.g. `app-v1.2.3`), compare via `semver::Version`,
  fall back to dotted-numeric tuple comparison for 2-part or 4-part versions
  (e.g. `1.2`, `2026.1.2.3`), and support case-insensitive prefix matching for
  `upstream = "commit"` short/full SHAs.
- **Exit code contract:** Return `0` on success, `1` on config/runtime failure,
  and `2` when `--fail-on-outdated` is passed and any target is outdated or any
  compose image uses a floating tag.
- **Notification matching (`relwatch notify`):** Fetch unread (or `--all`)
  GitHub notifications filtered to `Release` reasons, extract the version from
  `subject.title` with fallback to `subject.latest_comment_url` / releases API,
  match `repository.full_name` (case-insensitive) against configured targets,
  and display installed vs notified version alongside `upgrade_cmd`.

## 6. Tests & Verification

1. Add unit tests in `src/version.rs`, `src/config.rs`, `src/cli.rs`, and
   `src/probe/compose.rs` covering SemVer/numeric/commit comparisons, regex
   extraction, notification title parsing, layered config precedence,
   `Cli::try_parse_from` argument parsing, and compose image
   extraction/floating-tag detection.
2. Add mocked HTTP integration tests using `wiremock` covering GitHub releases,
   tags, commits, notifications, rate-limit handling, OCI tag lookups, and HTTP
   probes without live network access.
3. Add fixture files under `tests/fixtures/` and black-box CLI tests in
   `tests/cli.rs` guarded by the cross-compilation `--version` child-binary
   preflight check.
4. Before finishing, run the `Taskfile.yml` check task and verify
   `cargo fmt --all -- --check`,
   `cargo clippy --workspace --all-targets --all-features -- -D warnings`,
   `cargo test`, `rumdl check .`, `taplo fmt --check`, and `taplo lint` all pass
   with zero warnings.

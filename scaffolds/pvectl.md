# Scaffold `pvectl` — Rust CLI for Proxmox VE

Create a new Rust CLI repository named `pvectl` (a fast, agent-friendly Rust
CLI for Proxmox VE—like `kubectl` or `hbctl`—for managing standalone and
clustered Proxmox nodes, LXC containers, VMs, snapshots, logs, Wake-on-LAN,
and parallel `pct exec` / SSH fan-out).

## 0. Reference Repository & Shape (Inspect First)

Before creating any files, inspect `/home/nicholas/git/nicholaswilde/tfa` and
mirror its exact repository shape, conventions, and tooling—adapting names,
descriptions, and domain modules for `pvectl`:

- **Project layout & dotfiles:** Match the directory structure, `.gitignore`,
  `LICENSE`, `build.rs`, `.env.example`, `.rumdl.toml`, `zensical.toml`,
  `llms.txt`, `llms-full.txt`, `docs/*.md` (`README.md`, `index.md`,
  `installation.md`, `usage.md`, `configuration.md`, `about.md`, `security.md`,
  `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`), `assets/`, `completions/`,
  `AGENTS.md`, `.agents/rules/` global symlinks plus `pvectl-project.md`, and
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
  (`Command::new(env!("CARGO_BIN_EXE_pvectl"))`) with a `--version` preflight
  check for QEMU/cross targets and keep CLI flag coverage in in-process
  `Cli::try_parse_from` unit tests.
- **Proxmox API reference:** Inspect
  `/home/nicholas/git/nicholaswilde/proxmox-mcp-rs/src/proxmox/` for existing
  Proxmox VE REST API types, `PVEAPIToken` / ticket authentication, and
  self-signed TLS configuration (`insecure` / `danger_accept_invalid_certs`).

Where any detail below overlaps with `tfa`'s conventions, **prefer `tfa`'s
exact structure and naming**.

## 1. Domain Modules & Layout

Following `tfa`'s layout, organize `pvectl`'s domain logic into:

- `src/cli.rs` — `clap` derive CLI parser, global flags, subcommands, and
  `Cli::try_parse_from` unit tests
- `src/config.rs` — layered config loader, node inventory, and LXC defaults
- `src/error.rs` — domain error enum via `thiserror` and exit-code mapping
- `src/output.rs` — unified `table`, `json`, and `plain` formatters
- `src/pve/` — Proxmox VE `/api2/json` REST API client:
  - `mod.rs` — client exports and multi-node coordinator
  - `client.rs` — `ProxmoxClient` (`PVEAPIToken` / ticket auth, TLS, retries)
  - `models.rs` — `NodeInfo`, `GuestInfo`, `InterfaceInfo`, `SnapshotInfo`,
    `LogEntry`, and `TemplateInfo`
- `src/ssh.rs` — SSH subprocess wrapper (`ssh` / `pct exec` with optional
  `ControlMaster` multiplexing, timeout, and stdout/stderr/exit-code capture)
- `src/wol.rs` — native UDP magic-packet sender (6x `0xFF` + 16x MAC), SSH
  relay fallback, and TCP/SSH/API readiness polling
- `src/commands/` — subcommand handlers:
  - `ls.rs` — unified node, LXC, and VM listing across nodes
  - `exec.rs` — single-target or parallel fan-out execution via `pct exec` or
    QEMU guest-agent
  - `ip.rs` — resolve primary IPv4/IPv6 addresses for guests
  - `ct.rs` — create (`--dry-run`, `--bootstrap`), start, stop, restart, and
    inspect LXC containers
  - `snap.rs` — list, create, rollback, and delete snapshots
  - `logs.rs` — fetch and filter node syslog entries by level/service
  - `wake.rs` — send Wake-on-LAN magic packets and wait for node readiness
  - `templates.rs` — list available LXC templates across nodes/storages
  - `init.rs` — scaffold a starter `.pvectl.toml`
  - `doctor.rs` — verify API tokens, TLS, SSH connectivity, and local config
  - `completions.rs` — generate shell completions (`bash`, `zsh`, `fish`,
    `powershell`, `elvish`)
  - `update.rs` — self-update via `self_update`
- `tests/` — fixture files (`tests/fixtures/`) and black-box plus `wiremock`
  integration tests (`tests/cli.rs`)

## 2. Dependencies (`Cargo.toml`)

Use pure-Rust crates aligned with `tfa`, `mdfm`, `hbctl`, and `proxmox-mcp-rs`
(`clap` with `derive`/`env`, `clap_complete`, `clap_mangen`, `anyhow`,
`thiserror`, `serde` with `derive`, `serde_json`, `toml`, `directories`,
`comfy-table`, `owo-colors` with `supports-colors`, `keyring`, `self_update`
with `ureq`/`rustls`/`progress-bar`/`github`/`archive-tar`/
`compression-tar-gz`/`archive-zip`/`compression-zip-deflate`/`checksums`), plus:

- **Async & Concurrency:** `tokio` (`rt-multi-thread`, `macros`, `process`,
  `time`, `sync`, `net`), `futures`
- **HTTP & URLs:** `reqwest` (`default-features = false`, `json`, `rustls-tls`,
  `cookies`), `url`
- **Matching & Time:** `globset`, `chrono`
- **Dev/Testing:** `assert_cmd`, `predicates`, `tempfile`, `wiremock`

## 3. CLI Interface

Implement the following global flags and subcommands:

- **Global flags:**
  - `--config <PATH>` (env: `PVECTL_CONFIG`, optional explicit config override)
  - `--node <NODE>` (env: `PVECTL_NODE`, filter or target node override)
  - `--output <table|json|plain>` (env: `PVECTL_OUTPUT`, default: `table`)
  - `--concurrency <N>` (env: `PVECTL_CONCURRENCY`, default: `8`)
  - `--timeout <SECS>` (env: `PVECTL_TIMEOUT`, default: `30`)
  - `--insecure` (env: `PVECTL_INSECURE`, accept self-signed Proxmox TLS certs)
- **Subcommands:**
  - `pvectl ls [--node <NODE>] [--type lxc|vm|node] [--status running|stopped]`
    — list nodes, LXCs, and VMs across all configured nodes.
  - `pvectl exec <TARGET> [--node <NODE>] [--all] [--match <GLOB>]`
    `[--running] -- <CMD...>` — execute commands on one guest or fan out in
    parallel across matching guests.
  - `pvectl ip <TARGET> [--node <NODE>] [--ipv6]` — print guest IP address.
  - `pvectl ct create <HOSTNAME> --node <NODE> [--vmid <ID>]`
    `[--template <NAME>] [--dry-run] [--bootstrap]` — create an LXC container
    with configured defaults and optional post-setup bootstrap.
  - `pvectl ct start|stop|restart|status <TARGET> [--node <NODE>]` — manage
    container lifecycle state.
  - `pvectl snap ls|create|rollback|del <TARGET> [NAME] [--node <NODE>]` —
    manage guest snapshots.
  - `pvectl logs [--node <NODE>] [--level err|warn|info] [--service <TAG>]`
    `[--limit <N>]` — view and filter node syslog entries.
  - `pvectl wake <NODE> [--via <SSH_HOST>] [--wait] [--timeout <SECS>]`
    `[--check-only] [--force]` — wake an offline node via WoL and poll
    readiness.
  - `pvectl templates [--node <NODE>] [--storage <STORAGE>]` — list LXC OS
    templates.
  - `pvectl init [--force]` — write a starter `.pvectl.toml`.
  - `pvectl doctor` — verify node API reachability, tokens, and `ssh`.
  - `pvectl completions <SHELL>` — print shell completions to stdout.
  - `pvectl update` — self-update `pvectl` from GitHub Releases.

## 4. Layered Configuration

Mirror `tfa`'s layered config precedence (CLI flags > `PVECTL_*` env vars >
project-local `.pvectl.toml` > user global `~/.config/pvectl/config.toml` >
defaults):

```toml
[defaults]
output = "table"
concurrency = 8
timeout_secs = 30
insecure = true

[lxc_defaults]
unprivileged = false
nesting = true
bridge = "vmbr0"
ip = "dhcp"
ip6 = "slaac"
template_match = "debian-13-standard"

[[nodes]]
name = "pve04"
api_url = "https://192.168.1.66:8006"
ssh_host = "pve04"
token_env = "PVE04_API_TOKEN"
insecure = true

[[nodes]]
name = "pve03"
api_url = "https://192.168.1.141:8006"
ssh_host = "pve03"
token_env = "PVE03_API_TOKEN"
mac = "1c:69:7a:a6:86:d5"
broadcast = "192.168.1.255"
wol_relay = "pve04"
insecure = true
```

## 5. Core Engine Requirements

- **Multi-node aggregation & name resolution:** Query all configured standalone
  or clustered nodes concurrently (`tokio::sync::Semaphore`) so `pvectl ls` and
  `<TARGET>` resolution (`name` or numeric `vmid`) work seamlessly across
  independent nodes (`pve01`, `pve03`, `pve04`); return a clear disambiguation
  error when a guest name exists on multiple nodes and `--node` is omitted.
- **Secret safety:** Resolve API tokens from `token_env` environment variables or
  the OS keyring (`keyring` crate)—never require plaintext secrets inside
  `.pvectl.toml`.
- **Execution & fan-out (`pvectl exec`):** For LXC containers, run
  `ssh <ssh_host> pct exec <vmid> -- <cmd>`; for QEMU VMs, call the Proxmox
  QEMU guest-agent API (`/agent/exec` and poll `/agent/exec-status`) with SSH
  fallback. Collect `(node, vmid, name, exit_code, stdout, stderr)` per target
  for structured JSON or Catppuccin-colored prefixed output.
- **Wake-on-LAN (`pvectl wake`):** Validate MAC addresses, build 102-byte
  magic packets natively over UDP broadcast (or dispatch via `--via <ssh_host>`
  relay for cross-VLAN/Tailscale hosts), and poll TCP port `22` plus Proxmox
  API port `8006` until reachable or `--timeout` expires.
- **LXC scaffolding (`pvectl ct create`):** Support `--dry-run` (prints the
  generated `pct create` and optional `--bootstrap` commands without running
  them) and idempotent post-setup (`openssh-server`, `syncthing`, purge
  `cloud-init`, `PermitRootLogin yes`).
- **Exit code contract:** Return `0` on success, `1` on config, API, or runtime
  errors, and propagate non-zero exit status for single-target `pvectl exec` (or
  aggregate non-zero when any fan-out target fails).

## 6. Tests & Verification

1. Add unit tests covering MAC parsing and 102-byte WoL magic packet
   construction, multi-node target resolution (VMID, hostname, and ambiguous
   name handling), `pct create` command rendering, log priority filtering,
   layered config precedence, and `Cli::try_parse_from`.
2. Add mocked Proxmox API integration tests via `wiremock` covering `/nodes`,
   `/lxc`, `/qemu`, `/interfaces`, `/snapshot`, `/syslog`, `/agent/exec`, and
   auth/TLS error responses without live Proxmox hosts.
3. Add fixture files under `tests/fixtures/` and black-box CLI tests in
   `tests/cli.rs` guarded by the cross-compilation `--version` child-binary
   preflight check.
4. Before finishing, run the `Taskfile.yml` check task and verify
   `cargo fmt --all -- --check`,
   `cargo clippy --workspace --all-targets --all-features -- -D warnings`,
   `cargo test`, `rumdl check .`, `taplo fmt --check`, and `taplo lint` all pass
   with zero warnings.

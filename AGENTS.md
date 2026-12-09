# Antigravity CLI Config (AGENTS.md)

Entry point and operational guidelines for AI agents working in this repository.

---

## Project Overview

`agy-config` is an [enstow](https://github.com/nicholaswilde/enstow) dotfiles repository managing Google Antigravity CLI (`agy`) configuration, Model Context Protocol (MCP) servers, plugins, global rules, and custom skills symlinked directly into `~/.gemini/`.

### Key Structure & File Locations

```text
.
├── agy/
│   ├── .gemini/
│   │   ├── antigravity-cli/
│   │   │   └── settings.json       # CLI permissions, trusted workspaces, model settings
│   │   └── config/
│   │       ├── config.json         # Plugin configurations
│   │       ├── mcp_config.json     # MCP server registrations (codegraph, serena, etc.)
│   │       ├── rules/              # Behavioral and security rules
│   │       └── skills/             # Custom skills library
│   └── .enstowignore               # Git-style ignore patterns for enstow
├── .enstow.toml                    # enstow package registry and recipients config
├── .gitignore                      # Git ignore rules
├── repos.toml                      # Tag-based catalog for multi-repo batch scripts
├── scaffolds/                      # Markdown specs for scaffolding new repositories
├── scripts/
│   └── batch.py                    # Catalog-driven batch runner (list, sync, zensical-update)
├── Taskfile.yml                    # enstow and repo automation workflows
└── README.md                       # Project documentation
```

---

## Tooling & Common Workflows

This project uses [Task](https://taskfile.dev/) to orchestrate [enstow](https://github.com/nicholaswilde/enstow) operations. `enstow` auto-discovers `.enstow.toml` from repository root (`prune = true`, `mask_secrets = true`).

### Task Commands

- **Install/verify enstow**: `task deps`
- **Dry-run apply**: `task test` (`enstow apply --dry-run`)
- **Apply symlinks**: `task apply` (aliases: `task stow`, `task install`)
- **Dry-run restow**: `task restow:test`
- **Re-apply symlinks**: `task restow`
- **Dry-run unstow**: `task unstow:test` (alias: `task del:test`)
- **Unstow / Delete symlinks**: `task unstow` (aliases: `task del`, `task delete`)
- **Scrub symlinks/secrets**: `task scrub`
- **Inspect status / diff / health**: `task status` (`-- --check` for non-zero exit on drift), `task diff`, `task doctor`
- **Audit staged secrets / install pre-commit hook**: `task check-secrets` (`enstow doctor --staged -s .`), `task install-hooks`
- **Install plugins**: `task plugins`
- **Check dirty repo**: `task notify:check`
- **Install dirty notify timer**: `task notify:install`
- **Check notify timer status**: `task notify:status`
- **Lint markdown**: `task lint:md` (`rumdl check .`)
- **Format markdown**: `task fmt:md` (`rumdl fmt .`)
- **Lint YAML**: `task lint:yaml` (`yamllint-rs .`)
- **Lint all**: `task lint`
- **Batch repo catalog**: `task batch:list`, `task batch:sync`, `task batch:zensical`, `task batch:sync-agents`, `task batch:fix-context-mode`, `task batch:context7`, `task batch:run-skill`, `task batch:test`

### Git & Commit Guidelines

- **Format**: Conventional Commits (`feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `style:`).
- **Subject length**: ≤ 50 characters, concise and lowercase imperative mood.
- **Body**: Include only when context/reasoning ("why") is non-obvious.
- **Scope**: Explicit file staging (`git add <file>`), avoid indiscriminate `git add .`.

---

<!-- rtk-begin -->
## RTK Command Guidelines

- **Git Operations**: Prefix `git` commands with `rtk` (e.g., `rtk git status`, `rtk git diff`, `rtk git log`, `rtk git commit`, `rtk git push`).
- **GitHub CLI**: Prefix `gh` commands with `rtk` and pipe to `cat` (e.g., `rtk gh issue list | cat`, `rtk gh pr status | cat`). Always pipe to bypass interactive pagers.
- **File & Directory Inspection**: Use `rtk ls`, `rtk tree`, `rtk find`, or `rtk read` when listing or reading files for token-optimized output.
- **Searching**: Use `rtk rg` or `rg` (ripgrep) for line search pattern matching to save tokens.
- **Spellchecking**: Run `rtk typos --format brief`; `--format brief` strips visual code context blocks to conserve tokens.
- **Link Checking**: Run `rtk lychee --no-progress [optional: --offline] <target>`; always pass `--no-progress` to suppress terminal escape sequences, and `--offline` when validating local file links.
- **TOML Operations**: Prefix `taplo` commands with `rtk` (e.g., `rtk taplo fmt`, `rtk taplo lint`, `rtk taplo check`).
- **Markdown Operations**: Prefix `rumdl` commands with `rtk` (e.g., `rtk rumdl check .`, `rtk rumdl fmt .`).
- **Ripwire Operations**: Prefix `ripwire` commands with `rtk` (e.g., `rtk ripwire <dir> --for="<task>"`). Always invoke via CLI, never register or use MCP.
- **Python Execution**: Prefix Python commands and scripts with `rtk uv` (e.g., `rtk uv run <script>`, `rtk uv add`, `rtk uv sync`).
- **File Discovery**: Prefer `rtk fd` over `find` (see `fd-rules.md`).
- **Build & Test Outputs**: Use `rtk err` or `rtk test` when running build/test commands to filter output to errors/failures only (e.g., `rtk test task test`).
- **Exceptions**: Inside `ctx_execute` / `ctx_batch` sandbox code, skip `rtk` (only printed output enters context). Drop `rtk` when exact raw bytes or patch required (`git diff` patch).
<!-- rtk-end -->

<!-- context-mode-begin -->
## Context-Mode Routing Guidelines

- **Derive, Do Not Dump**: Do NOT use `ctx_execute` (with or without `file`) to dump whole file or full config. Print only specific value, matches, count, or known line range needed.
- **Tool Call Surface**: When using MCP wrappers, call `call_mcp_tool` with `ServerName: "context-mode_context-mode"` (or `"context-mode"`) and `ToolName: "ctx_execute"`, `"ctx_batch"`, `"ctx_index"`, `"ctx_search"`, `"ctx_resume"`, `"ctx_stats"`, or `"ctx_doctor"`.
- **Plugin MCP Server**: Retain plugin MCP server; do not duplicate `context-mode` in `mcp_config.json`.
- **Mandatory Routing**:
  - For analyze/count/filter/compare/search/parse/transform tasks, write code with `ctx_execute` and print only final answer.
  - For analyzing/exploring inside file, use `ctx_execute` with `file` param (pass absolute path if MCP CWD differs from repo root). Use native `read_file` only when editing requires exact bytes or small known range.
  - Use `ctx_batch` for multi-command repository reconnaissance.
  - Use `ctx_execute` for shell commands whose output may exceed short fixed answer.
  - Use `ctx_index` (`url`) for web content, then `ctx_search` to query it.
  - Return only derived answers, concise summaries, selected snippets, or file paths.
<!-- context-mode-end -->

<!-- ponytail-begin -->
## Ponytail (Lazy Senior Dev Mode) Guidelines

- **Stop at first rung that holds**:
  1. Need to build at all? (YAGNI)
  2. Already in codebase? Reuse existing helpers/utils/patterns.
  3. Stdlib does it? Use it.
  4. Native platform feature covers it? Use it.
  5. Installed dependency solves it? Use it.
  6. Can be one line? One line.
  7. Only then: write minimum working code.
- **Bug fix = root cause, not symptom**: Fix shared function/path rather than individual callers.
- **Rules**:
  - No unrequested abstractions, boilerplate, or avoidable dependencies.
  - Deletion over addition. Boring over clever. Fewest files possible.
  - Shortest working diff wins once problem understood.
  - Mark deliberate simplifications cutting real corner with `ponytail:` comment naming ceiling and upgrade path.
  - Ensure logic leaves behind ONE runnable check (assert-based demo/self-check or small test file). Trivial one-liners need none.
<!-- ponytail-end -->

<!-- caveman-begin -->
## Caveman Guidelines

Respond terse like smart caveman. All technical substance stay. Only fluff die.

Rules:

- Drop: articles (a/an/the), filler (just/really/basically), pleasantries, hedging.
- Fragments OK. Short synonyms. Technical terms exact. Code unchanged.
- Pattern: [thing] [action] [reason]. [next step].
- Not: "Sure! I'd be happy to help you with that."
- Yes: "Bug in auth middleware. Fix:"

Switch level: /caveman lite|full|ultra|wenyan
Stop: "stop caveman" or "normal mode"

Auto-Clarity: drop caveman for security warnings, irreversible actions, user confused. Resume after.

Boundaries: code/commits/PRs written normal.
<!-- caveman-end -->

<!-- codegraph-begin -->
## CodeGraph

In repositories indexed by CodeGraph (`.codegraph/` directory exists at repo root), reach for it BEFORE grep/find or reading files when exploring code:

- **MCP tool**: `codegraph_explore` answers source + call path + blast radius in one call. Dynamic-dispatch hops included. Name file or symbol in query to read current line-numbered source.
- **Shell**: `codegraph explore "<symbol names or question>"`.

If no `.codegraph/` directory exists, skip CodeGraph entirely.
<!-- codegraph-end -->

<!-- serena-begin -->
## Serena Semantic Navigation & LSP Integration

Use Serena (`serena`) MCP tools for semantic navigation, AST symbol inspection, LSP diagnostics, and project memories:

1. **Map first**: Call `get_symbols_overview` on target file instead of reading entire file.
2. **Read target symbol only**: Call `find_symbol` with `include_body: true` for target function/class/method.
3. **Check callers**: Call `find_referencing_symbols` or `find_implementations` before signature or behavior changes.
4. **Edit by symbol**: Use `replace_symbol_body`, `insert_after_symbol`, `insert_before_symbol`, or `rename_symbol`. Use standard edit for small tweaks or non-code files.
5. **Verify diagnostics**: Call `get_diagnostics_for_file` after edits to catch LSP errors before full test run.
<!-- serena-end -->

<!-- headroom-begin -->
## Headroom MCP (Context Window Compression)

Use Headroom (`headroom`) MCP tools to manage context window consumption on large payloads:

- `headroom_compress`: Shrink large tool outputs or raw data.
- `headroom_retrieve`: Retrieve original content by hash if specific details needed.
- `headroom_stats`: Monitor headroom cache usage.
<!-- headroom-end -->

<!-- ripwire-begin -->
## Ripwire CLI Guidelines

Use `ripwire` CLI (prefixed with `rtk ripwire`) for AST codebase mapping, call graphs, blast radius, and structural queries:

- **CLI First**: Always invoke `rtk ripwire <dir> [flags]` via CLI; do NOT use MCP server.
- **Task Orientation**: `rtk ripwire <dir> --for="<task>"` for ranked signatures and bodies.
- **Task Bundle**: `rtk ripwire <dir> --pack-task="<task>" --legend=compact`.
- **Stack Trace / Error**: `rtk ripwire <dir> --from-trace=FILE --legend=compact` (`-` for stdin).
- **Call Graph**: `rtk ripwire <dir> --callers=SYM`, `--callees=SYM`, `--uses=SYM`.
- **Blast Radius**: `rtk ripwire <dir> --impact=SYM --legend=compact` before changing shared code.
- **Quality Delta & Gate**: `rtk ripwire <dir> --quality-delta --legend=compact` and `--test-gate --legend=compact`.
- **Atomic Edits**: `rtk ripwire <dir> --replace-symbol-body=SYM --edit-payload=FILE` without whole-file re-reading.
<!-- ripwire-end -->

<!-- context7-begin -->
## Context7 Live Docs CLI (`ctx7`)

Use `ctx7` CLI inside `ctx_execute` (`language: "shell"`) FIRST for library, framework, SDK, and GitHub-indexed project docs before `search_web`:

- **CLI Only**: Invoke `ctx7` (`npx -y ctx7@latest` fallback); no MCP server.
- **One-Step Search**: `ctx7 search "<query>" --library <name> [--library-version <ver>]`.
- **Resolve + Query**: `ctx7 library <name> "<query>"` -> `ctx7 docs <libraryId> "<query>"`.
- **Source / Upgrades**: `ctx7 code <libraryId> "<pattern>"`, `ctx7 get-upgrade-guide <libraryId> <from> [to]`.
- **Boundary**: Use `ctx_index` (`url`) for arbitrary URLs; `search_web` only if `ctx7` has no match.
<!-- context7-end -->

<!-- ripgrep-guidelines-begin -->
## Ripgrep Guidelines

- **Pattern Searching**: Always use `rg` (ripgrep) or `rtk rg` instead of standard `grep` to search text inside files quickly and save token output.
- **Scope**: Keep context small (`-C 1`), use `-l` for file listing.
<!-- ripgrep-guidelines-end -->

<!-- taplo-rules-begin -->
## Taplo TOML Rules

- **Prefix with RTK**: Always prefix `taplo` commands with `rtk` in interactive shells (e.g., `rtk taplo fmt`, `rtk taplo lint`).
- **Format**: Run `rtk taplo fmt` to format TOML files in-place (`.enstow.toml`, `.rumdl.toml`).
- **Validation**: Run `rtk taplo lint` to validate TOML syntax and schema.
<!-- taplo-rules-end -->

<!-- uv-rules-begin -->
## Python Tooling & Execution with `uv`

- **Execution**: Run tools via `rtk uv run <cmd>` and scripts via `rtk uv run <script>`. Never run bare `python`, `pip`, or `uv`.
- **Dependencies**: Manage via `rtk uv add` / `rtk uv remove`. Always keep `pyproject.toml` and `uv.lock` synchronized and committed.
- **Lock & Sync**: Run `rtk uv lock` or `rtk uv sync`. Use `uv sync --frozen` in CI.
<!-- uv-rules-end -->

<!-- fd-rules-begin -->
## File Discovery (`fd`)

- **Discovery**: Prefer `rtk fd` over `find`. Respects `.gitignore`, skips build dirs, parallel execution.
- **Common commands**: `rtk fd <pattern>`, `rtk fd -e <ext>`, `rtk fd -t d <dir>`, `rtk fd -t f --max-depth 2`.
<!-- fd-rules-end -->

<!-- sensitive-information-protection-begin -->
## Sensitive Information & Secrets Protection

NEVER commit or stage sensitive personal, financial, or security data to repository:

1. **Secrets & Credentials**: Strictly forbid staging or committing passwords, API tokens, auth credentials, private keys (`*.pem`, `*.key`, `id_rsa`, `id_ed25519`), `.env` files, or unencrypted secrets.
2. **Sanitized Configurations**: Ensure configuration files (`settings.json`, `mcp_config.json`) contain no plaintext secrets or personal access tokens.
3. **Age Encryption (`enstow`)**: Encrypt sensitive files with `enstow encrypt` (`.age` suffix; generate keys via `enstow keygen`, edit + deploy via `enstow edit --apply`); run `task check-secrets` (`enstow doctor --staged -s .`) and `task doctor` to audit permissions, `.gitignore` coverage, and leaks.
4. **Explicit Staging**: Never use `git add .` when untracked secret files exist; stage explicitly by name.
5. **Review Before Committing**: Always inspect `git status` and staged diffs before committing.
<!-- sensitive-information-protection-end -->

<!-- issue-management-begin -->
## GitHub Issue Management

- **Commit Closing**: GitHub issues only close automatically when commits containing `Fixes #<number>` are pushed to remote repository.
<!-- issue-management-end -->

<!-- karpathy-begin -->
## Karpathy Guidelines

- **Think Before Coding**: Don't assume. Surface tradeoffs and ambiguities before acting.
- **Simplicity First**: Minimum code that solves the problem. Nothing speculative.
- **Surgical Changes**: Touch only what you must. Clean up only your own mess. Every line traces to the request.
- **Goal-Driven Execution**: Define clear success criteria and verify independently.
<!-- karpathy-end -->

<!-- design-md-begin -->
## Google DESIGN.md Specification for GUIs

When designing, scaffolding, or styling GUIs (web apps, desktop UIs, mobile apps, or component libraries), adhere to Google's [DESIGN.md](https://github.com/google-labs-code/design.md) specification:

- Check for or establish `DESIGN.md` in repository root.
- Pair machine-readable design tokens in YAML front matter (`colors`, `typography`, `spacing`, `rounded`, `components`) with human-readable rationale in Markdown body.
- Treat tokens as normative values (no arbitrary ad-hoc inline styles).
- Default to **Catppuccin Mocha** palette for color tokens unless another brand identity is requested.
- Ensure WCAG AA contrast compliance (≥ 4.5:1 ratio).
<!-- design-md-end -->

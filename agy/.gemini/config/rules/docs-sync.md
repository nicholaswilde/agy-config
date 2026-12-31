---
trigger: always_on
description: "Keep repository documentation (README.md, llms.txt, llms-full.txt, docs/, AGENTS.md) synced with feature and behavior changes"
---

# Documentation Sync

## Rule

Whenever adding, updating, or removing features, CLI flags, tasks, config keys, APIs, templates, or behavior, audit and update all affected repository documentation before finishing task.

## Guidelines

1. **Audit All Present Doc Surfaces**: Update every applicable file present in repo — `README.md`, `llms.txt`, `llms-full.txt`, `docs/` (`usage.md`, `configuration.md`, `index.md`, `about.md`, etc.), `AGENTS.md`, and `.env.example` / config examples. Never invent doc surfaces repo does not use.
2. **Sync Generated CLI Artifacts**: When CLI flags or subcommands change, regenerate bundled examples, shell completions, and man pages if repo ships them.
3. **Verify Docs Gates**: Run repo doc/lint checks (`rtk rumdl check .`, `bunx biome check .`, `rtk typos --format brief`, or `task lint`) and static site build (e.g., `rtk uv run zensical build --clean` when `zensical.toml` exists; remove temporary `site/` if untracked).

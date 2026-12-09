---
trigger: always_on
description: "Context-mode bounded routing and in-sandbox data derivation"
---

# Enforce Context-Mode MCP Tools

## Rule

Always use `context-mode` MCP tools (`ServerName: "context-mode_context-mode"` or `"context-mode"`) instead of native tools for file inspection, command execution, and search.

## Tool Mappings

- **Command Execution:** Use `ctx_execute` (with `language: "shell"`) instead of `run_command`.
- **File Inspection / Analysis:** Use `ctx_execute` (with `file` param) instead of `view_file`.
- **Code/Pattern Search:** Use `ctx_search` or `ctx_batch` instead of `grep_search`.
- **Web Content:** Use `ctx_index` (`url`) then `ctx_search`.

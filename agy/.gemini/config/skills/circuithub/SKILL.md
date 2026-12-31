---
name: circuithub
description: >-
  Use circuithub CLI for PCB/PCBA quotes, bills of materials (BOMs), parts pricing,
  part search, revisions, and order previews. Trigger: /circuithub, "circuithub",
  "pcb quote", "pcba quote", "get a quote", "bill of materials", "bom", "part pricing",
  "part search", "order preview", "tsci quote".
---

# CircuitHub CLI (`circuithub`)

Use the `circuithub` CLI for PCB/PCBA quotes, BOM inspection/approval, component sourcing, project revisions, and non-committing order previews.

## Guardrails

- **Offline Minimum-Quantity Estimates by Default**: For `tscircuit` boards, run offline `bunx tsci quote estimate` at minimum quantities (`--quantity 5 --assembled 2` for JLCPCB, `--quantity 1` for CircuitHub) unless the user explicitly asks for other quantities, a live quote, upload, or BOM sync.
- **Auth Preflight**: Run `circuithub auth status --json` first. If `"state": "not_signed_in"`, stop and guide login (see Remote Auth below).
- **Never Invent Compliance/Fab Flags**: `--export-classification` (`not_export_controlled`, `EAR99`, `ECCN`, `ITAR`), `--confirm-drill-file`, and `--fabrication-source` MUST come explicitly from the user.
- **Confirm Before Mutating or Financial Actions**: Ask before running `project create`, `project revision create`, `project delete`, `project bom set-part|remove-part|set-dnp|clear-dnp`, `project board update|impedances`, `quote lock|unlock`, or `order create`.
- **Bound JSON Output**: Run `--json` queries inside `ctx_execute` (`language: "shell"`) and print only needed fields (prices, unmatched BOM lines, stock/lead times) instead of dumping full payloads.
- **No Secrets**: Never print or commit `~/.config/circuithub/credentials.json` or `circuithub auth token` output.

## Remote / Headless Login (`127.0.0.1:0`)

`circuithub auth login` binds an ephemeral loopback port and has no device flow or token env var. On a remote server without SSH port forwarding:

1. Shell 1 (remote): run `circuithub auth login` and copy the printed login URL.

2. Local browser: open the URL and approve sign-in; browser redirects to `http://127.0.0.1:<port>/<path>?code=...&state=...` and shows connection refused.

3. Shell 2 (remote): replay the redirect URL verbatim in single quotes:

   ```bash
   curl 'http://127.0.0.1:<port>/<path>?code=...&state=...'
   ```

4. Alternative: log in locally and `scp` `~/.config/circuithub/credentials.json` (`chmod 600`), avoiding simultaneous refresh-token use across machines.

## Offline-First Quoting (`tsci quote`)

Default to offline estimates at minimum quantities (no account, network, or upload):

```bash
# JLCPCB offline estimate (minimum: 5 PCBs, 2 assembled)
bunx tsci quote estimate boards/<board>/index.circuit.tsx --quantity 5 --assembled 2 [--no-assembly] [--json]

# CircuitHub offline estimate (minimum: 1 board)
bunx tsci quote estimate boards/<board>/index.circuit.tsx --circuithub --quantity 1 [--json]
```

Only when the user explicitly requests a live CircuitHub quote/upload (reuses `circuithub` CLI login via `CIRCUITHUB_TOKEN`, or `bunx tsci auth add-provider circuithub`):

```bash
CIRCUITHUB_TOKEN=$(circuithub auth token) bunx tsci quote create --circuithub \
  boards/<board>/index.circuit.tsx --workspace <slug> --export-classification <class> --quantity 1,5,25 --wait
bunx tsci quote refresh --circuithub [<revision-id>] --quantity 5,25 --wait
```

## Core Workflows

### 1. Discover Workspaces & Projects

```bash
circuithub workspace list
circuithub project list --workspace <slug>
circuithub project show <project> --workspace <slug>
circuithub project revision list <project> --workspace <slug>
```

### 2. Upload Design / New Revision (Confirm First)

Accepts KiCad (`.kicad_pro`, `.kicad_pcb`, `.kicad_sch`), Eagle XML, Altium, IPC-2581, ODB++, and CSV BOMs. In `tscircuit-boards`, build first (`task build:board BOARD=<board>`) to generate `dist/boards/<board>/index/kicad/`.

```bash
circuithub project create <name> <path>... --workspace <slug> --export-classification <class> --wait
circuithub project revision create <project> <path>... --workspace <slug> --wait
circuithub project watch <project> --workspace <slug>
```

### 3. Inspect BOM & Search Parts

```bash
circuithub project bom list <project> --workspace <slug> --json
circuithub distributor list
circuithub part search --mpn <mpn> [--manufacturer <mfr>] --json
circuithub part search --distributor <key> --dpn <dpn> --json
circuithub part search "<free-text>" --json
```

Mutating BOM updates (confirm first):

```bash
circuithub project bom set-part <bom-line-id> <part-id>
circuithub project bom remove-part <bom-line-id> <part-id>
circuithub project bom set-dnp <bom-line-id> <ref>
circuithub project bom clear-dnp <bom-line-id> <ref>
```

### 4. Manufacturing Quotes & Per-Part Cost Breakdown

```bash
circuithub quote list --project <project-id> --workspace <slug> [--json]
circuithub quote create --revision <rev-id> --quantity <qty> --workspace <slug> --json
circuithub quote show <quote-id> --workspace <slug> --json
circuithub quote parts <quote-id> --workspace <slug> --json
```

Price lock (1 week; freezes revision board config — confirm first):

```bash
circuithub quote lock <quote-id> --workspace <slug>
circuithub quote unlock <quote-id> --workspace <slug>
```

### 5. Board Spec & Non-Committing Order Preview

```bash
circuithub project board show --revision <rev-id> --workspace <slug>
circuithub order shipping-options --workspace <slug> ...
circuithub order preview --workspace <slug> --file order-selection.json --json
```

Verify unfamiliar subcommand flags via `circuithub <cmd> --help` before running.

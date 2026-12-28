# `tscircuit-boards` Repository Scaffold

A TDD-driven, multi-board [tscircuit](https://tscircuit.com/) repository configured for **Bun**, **Taskfile**, **RTK**, **agy-config** global agent rules, and **GitHub Actions** with containerized **KiCad DRC**.

---

## 1. Directory Layout

```text
tscircuit-boards/
├── AGENTS.md                         # TDD workflow & RTK execution rules
├── README.md
├── Taskfile.yml                      # Parameterized task runner
├── package.json
├── tsconfig.json
├── tscircuit.config.json             # Multi-board globs & KiCad/image outputs
├── .gitignore
├── .github/
│   ├── FUNDING.yml                   # Sponsorships config
│   └── workflows/
│       └── ci.yml                    # Typecheck, Bun TDD, tsci build, KiCad DRC
├── .agents/
│   ├── rules/                        # Symlinked from agy-config via `task agents:sync`
│   └── skills/
│       └── tscircuit/                # Installed via `npx skills add tscircuit/skill`
├── test/
│   └── helpers.ts                    # Shared Circuit JSON + @tscircuit/checks harness
├── lib/
│   └── power/                        # Reusable subcircuits with colocated *.test.tsx
└── boards/
    └── example-led/
        ├── index.circuit.tsx         # Board implementation
        └── index.test.tsx            # Spec-first TDD tests
```

---

## 2. One-Shot Bootstrap Script

Save and run this script to initialize the entire repository locally:

````bash
#!/usr/bin/env bash
set -euo pipefail

REPO_NAME="tscircuit-boards"
GITHUB_OWNER="nicholaswilde"

mkdir -p "$REPO_NAME"
cd "$REPO_NAME"

git init -b main
bunx tscircuit init
bun add -d @tscircuit/core @tscircuit/checks

mkdir -p .github/workflows .agents/rules .agents/skills boards/example-led lib/power test
rm -f index.tsx

cat << 'EOF' >> .gitignore

# Build artifacts & KiCad local state
dist/
*.lck
*-backups/
*.kicad_prl
EOF

cat << 'EOF' > .github/FUNDING.yml
---
github: nicholaswilde
EOF

cat << 'EOF' > .github/workflows/ci.yml
name: CI

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]

concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

jobs:
  build-and-test:
    name: Typecheck, Test & Build
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Setup Bun
        uses: oven-sh/setup-bun@v2

      - name: Install dependencies
        run: bun install --frozen-lockfile

      - name: Typecheck
        run: bunx tsc --noEmit

      - name: Run TDD & @tscircuit/checks tests
        run: bun test

      - name: Build all boards
        run: bunx tsci build

      - name: Upload build artifacts (KiCad + previews)
        uses: actions/upload-artifact@v4
        with:
          name: board-dist
          path: dist/
          retention-days: 7

  kicad-drc:
    name: KiCad DRC
    runs-on: ubuntu-latest
    needs: build-and-test
    container:
      image: kicad/kicad:9.0
    steps:
      - name: Download build artifacts
        uses: actions/download-artifact@v4
        with:
          name: board-dist
          path: dist/

      - name: Run KiCad DRC on all exported PCBs
        run: |
          set -euo pipefail
          mapfile -t pcbs < <(find dist -name '*.kicad_pcb' | sort)

          if [ "${#pcbs[@]}" -eq 0 ]; then
            echo "No .kicad_pcb files found in dist/."
            exit 1
          fi

          failed=0
          for pcb in "${pcbs[@]}"; do
            echo "::group::DRC: $pcb"
            if ! kicad-cli pcb drc --exit-code-violations --severity-error "$pcb"; then
              failed=1
            fi
            echo "::endgroup::"
          done

          exit "$failed"
EOF

cat << 'EOF' > tscircuit.config.json
{
  "$schema": "https://cdn.jsdelivr.net/npm/@tscircuit/cli/types/tscircuit.config.schema.json",
  "mainEntrypoint": "boards/example-led/index.circuit.tsx",
  "includeBoardFiles": ["boards/**/*.circuit.tsx"],
  "snapshotsDir": "__snapshots__",
  "ignoredFiles": ["dist", "node_modules", ".git"],
  "build": {
    "circuitJson": true,
    "previewImages": true,
    "kicadProject": true
  }
}
EOF

cat << 'EOF' > test/helpers.ts
import { Circuit } from "@tscircuit/core"
import { runAllChecks } from "@tscircuit/checks"
import type { ReactElement } from "react"

export async function renderCircuit(element: ReactElement) {
  const circuit = new Circuit()
  circuit.add(element)
  await circuit.renderUntilSettled()

  const json = circuit.getCircuitJson()
  const errors = json.filter((el: any) => el.type?.endsWith("_error"))
  const drcErrors = await runAllChecks(json)

  return {
    json,
    errors,
    drcErrors,
    board: json.find((el: any) => el.type === "pcb_board") as any,
    components: json.filter((el: any) => el.type === "source_component") as any[],
    traces: json.filter((el: any) => el.type === "source_trace") as any[],
  }
}
EOF

cat << 'EOF' > boards/example-led/index.circuit.tsx
export default () => (
  <board width="20mm" height="15mm">
    <pinheader
      name="J1"
      pinCount={2}
      pitch="2.54mm"
      pcbX={-6}
      pcbY={0}
      pinLabels={{ pin1: "VCC", pin2: "GND" }}
    />
    <resistor
      name="R1"
      resistance="330ohm"
      footprint="0603"
      pcbX={0}
      pcbY={2}
    />
    <led
      name="D1"
      color="green"
      footprint="0603"
      pcbX={5}
      pcbY={2}
    />
    <trace from=".J1 > .pin1" to=".R1 > .pin1" />
    <trace from=".R1 > .pin2" to=".D1 > .anode" />
    <trace from=".D1 > .cathode" to=".J1 > .pin2" />
  </board>
)
EOF

cat << 'EOF' > boards/example-led/index.test.tsx
import { describe, expect, test } from "bun:test"
import { renderCircuit } from "../../test/helpers"
import Board from "./index.circuit"

describe("example-led board", () => {
  test("compiles with zero circuit errors and passes DRC checks", async () => {
    const { errors, drcErrors } = await renderCircuit(<Board />)
    expect(errors).toEqual([])
    expect(drcErrors).toEqual([])
  })

  test("meets board dimension constraints (20mm x 15mm)", async () => {
    const { board } = await renderCircuit(<Board />)
    expect(board).toBeDefined()
    expect(board.width).toBe(20)
    expect(board.height).toBe(15)
  })

  test("contains required BOM components and values", async () => {
    const { components } = await renderCircuit(<Board />)
    const byName = Object.fromEntries(components.map((c) => [c.name, c]))

    expect(byName.J1).toBeDefined()
    expect(byName.R1?.resistance).toBe(330)
    expect(byName.D1?.ftype).toBe("simple_led")
  })

  test("routes all three required signal/power traces", async () => {
    const { traces } = await renderCircuit(<Board />)
    expect(traces.length).toBeGreaterThanOrEqual(3)
  })
})
EOF

cat << 'EOF' > Taskfile.yml
version: '3'

vars:
  BOARD: '{{.BOARD | default "example-led"}}'
  BOARD_DIR: 'boards/{{.BOARD}}'
  BOARD_FILE: 'boards/{{.BOARD}}/index.circuit.tsx'
  TEST_FILE: 'boards/{{.BOARD}}/index.test.tsx'
  DIST_DIR: 'dist/boards/{{.BOARD}}'
  AGY_RULES_DIR: '{{.AGY_RULES_DIR | default "/home/nicholas/git/nicholaswilde/agy-config/agy/.gemini/config/rules"}}'

tasks:
  default:
    desc: List available tasks
    cmds:
      - task --list

  agents:sync:
    desc: Symlink global rules from agy-config into .agents/rules/
    preconditions:
      - sh: '[ -d "{{.AGY_RULES_DIR}}" ]'
        msg: "agy-config rules directory not found at {{.AGY_RULES_DIR}}"
    cmds:
      - mkdir -p .agents/rules .agents/skills
      - |
        for rule in "{{.AGY_RULES_DIR}}"/*.md; do
          [ -e "$rule" ] || continue
          ln -sfn "$rule" ".agents/rules/$(basename "$rule")"
        done

  setup:
    desc: Install dependencies, sync agy-config rules, and install tscircuit skill
    cmds:
      - bun install
      - task: agents:sync
      - npx skills add tscircuit/skill

  dev:
    desc: Start local live preview server (2D/3D/Schematic)
    cmds:
      - bunx tsci dev {{.BOARD_FILE}}

  typecheck:
    desc: Run TypeScript typechecking
    cmds:
      - bunx tsc --noEmit

  test:
    desc: Run all board and library tests
    cmds:
      - bun test

  test:board:
    desc: Run tests for a single board (usage: task test:board BOARD=example-led)
    cmds:
      - bun test {{.TEST_FILE}}

  test:watch:
    desc: Run tests in watch mode for tight TDD loops
    cmds:
      - bun test --watch {{.BOARD_DIR}}

  build:
    desc: Build all boards in boards/
    cmds:
      - bunx tsci build

  build:board:
    desc: Build a single board with preview images
    cmds:
      - bunx tsci build {{.BOARD_FILE}} --preview-images

  debug:route:
    desc: Dump autorouter debug output for a single board
    cmds:
      - bunx tsci build {{.BOARD_FILE}} --autorouter-debug

  snapshot:
    desc: Verify visual regression snapshots
    cmds:
      - bunx tsci snapshot

  snapshot:update:
    desc: Update visual regression snapshot baselines
    cmds:
      - bunx tsci snapshot --update

  drc:
    desc: Run KiCad DRC on an exported board (requires kicad-cli)
    preconditions:
      - sh: command -v kicad-cli
        msg: "kicad-cli not found in PATH; skipping KiCad DRC."
    cmds:
      - kicad-cli pcb drc --exit-code-violations --severity-error {{.DIST_DIR}}/{{.BOARD}}.kicad_pcb

  verify:
    desc: Full TDD verification gate (typecheck -> unit/DRC tests -> build -> KiCad DRC)
    cmds:
      - task: typecheck
      - task: test:board
        vars: { BOARD: '{{.BOARD}}' }
      - task: build:board
        vars: { BOARD: '{{.BOARD}}' }
      - task: drc
        vars: { BOARD: '{{.BOARD}}' }

  new:
    desc: Scaffold a new board with a failing TDD spec first (usage: task new BOARD=my-sensor)
    preconditions:
      - sh: '[ ! -d "{{.BOARD_DIR}}" ]'
        msg: "Board directory {{.BOARD_DIR}} already exists."
    cmds:
      - mkdir -p {{.BOARD_DIR}}
      - |
        cat << 'INNER' > {{.BOARD_FILE}}
        export default () => (
          <board width="30mm" height="20mm">
            {/* Implement circuit to satisfy index.test.tsx */}
          </board>
        )
        INNER
      - |
        cat << 'INNER' > {{.TEST_FILE}}
        import { describe, expect, test } from "bun:test"
        import { renderCircuit } from "../../test/helpers"
        import Board from "./index.circuit"

        describe("{{.BOARD}} board", () => {
          test("compiles with zero circuit errors and passes DRC checks", async () => {
            const { errors, drcErrors } = await renderCircuit(<Board />)
            expect(errors).toEqual([])
            expect(drcErrors).toEqual([])
          })

          test("defines required components (replace with real specs)", async () => {
            const { components } = await renderCircuit(<Board />)
            expect(components.length).toBeGreaterThan(0)
          })
        })
        INNER

  clean:
    desc: Remove build artifacts
    cmds:
      - rm -rf dist
EOF

cat << 'EOF' > AGENTS.md
# Board Design Guidelines (TDD)

## Shell Execution (RTK)
- Always prefix shell commands with `rtk` to minimize token usage (e.g., `rtk task ...`, `rtk git status`, `rtk ls boards/`).
- Use `rtk proxy <cmd>` only when raw, unfiltered output is required to diagnose a failing test, DRC violation, or autorouter error.

## Repo Structure
- Place each board in `boards/<board-name>/index.circuit.tsx`.
- Place board specs in `boards/<board-name>/index.test.tsx`.
- Place reusable subcircuits in `lib/` with colocated `*.test.tsx` files.
- Prefer standard SMD footprints (`0603`, `0805`, `soic8`) or explicit `jlcpcb:C...` / `kicad:...` references.

## Workflow (Red -> Green -> Refactor)
1. **Scaffold:** Run `rtk task new BOARD=<board-name>` for any new board.
2. **Red (Write Specs First):** Before editing `index.circuit.tsx`, encode all requirements in `boards/<board-name>/index.test.tsx`:
   - Board dimensions and mounting constraints
   - Required components, values, and footprints
   - Required nets/traces and zero `_error` / `@tscircuit/checks` DRC violations
   - Run `rtk task test:board BOARD=<board-name>` and confirm the new tests fail.
3. **Green (Implement):** Edit `boards/<board-name>/index.circuit.tsx` (extracting shared blocks into `lib/` with their own `*.test.tsx`) until `rtk task test:board BOARD=<board-name>` passes.
4. **Verify & Inspect:** Run `rtk task verify BOARD=<board-name>` (typecheck, tests, build with preview images, and KiCad DRC if installed).
   - If a test or DRC check fails and you need full unfiltered output, re-run with `rtk proxy task test:board BOARD=<board-name>` or `rtk proxy task drc BOARD=<board-name>`.
   - Inspect `dist/boards/<board-name>/schematic.svg` and `pcb.svg` for layout issues.
   - If autorouting fails, run `rtk task debug:route BOARD=<board-name>` and inspect `dist/autorouter-debug/`.
5. **Lock Visuals:** Once the layout looks right, run `rtk task snapshot:update` to lock visual regressions.
6. **CI Parity:** Pull requests automatically run `bunx tsc --noEmit`, `bun test`, `bunx tsci build`, and containerized `kicad-cli` DRC via `.github/workflows/ci.yml`.
EOF

cat << 'EOF' > README.md
# tscircuit-boards

TDD-driven PCB and schematic designs built with [tscircuit](https://tscircuit.com/), tested with Bun + `@tscircuit/checks`, automated with [Taskfile](https://taskfile.dev/), and validated on PRs via GitHub Actions + KiCad DRC.

## Quick Start

```bash
task setup
task dev BOARD=example-led
```

## Workflow (Red -> Green -> Refactor)

1. Scaffold a new board (creates `index.circuit.tsx` and a failing `index.test.tsx`):

   ```bash
   task new BOARD=my-board
   ```
2. Write board dimensions, BOM, and net assertions in `boards/my-board/index.test.tsx`.
3. Run tests in watch mode while implementing `index.circuit.tsx`:

   ```bash
   task test:watch BOARD=my-board
   ```
4. Run the full verification gate (typecheck, unit/DRC tests, build + preview images, and KiCad DRC if installed):

   ```bash
   task verify BOARD=my-board
   ```
5. Lock visual regression snapshots once the layout looks right:

   ```bash
   task snapshot:update
   ```

EOF

task setup
task verify BOARD=example-led

git add .
git commit -m "chore: scaffold tscircuit-boards repo with TDD workflow and CI"

````

---

## 3. Publish to GitHub (Default Settings)

Create the repository, disable the wiki, enable auto-delete head branches, and verify the settings:

```bash
cd tscircuit-boards
rtk gh repo create nicholaswilde/tscircuit-boards --public --source=. --push
rtk gh repo edit nicholaswilde/tscircuit-boards --enable-wiki=false --delete-branch-on-merge | cat
rtk gh api repos/nicholaswilde/tscircuit-boards --jq '{has_wiki, delete_branch_on_merge}' | cat
```

Confirm the API response returns `has_wiki: false` and `delete_branch_on_merge: true`.

> **Reminder:** If the **Sponsor** button does not appear automatically after pushing `.github/FUNDING.yml`, enable **Settings → Features → Sponsorships** in the GitHub UI.

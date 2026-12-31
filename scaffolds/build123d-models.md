# `build123d-models` Repository Scaffold Specification

A code-first, TDD-driven 3D CAD repository using **build123d** (Python + OpenCASCADE) for designing parametric solid models, previewing them live in a local browser, validating manufacturability (DFM) in CI, and exporting print-ready artifacts.

> **3D Printing Prototype Service Submission:** Always submit **STEP (`.step`)** files to 3D printing prototype services (e.g., JLCPCB, PCBWay, Craftcloud, Xometry, Protolabs) to preserve exact B-Rep geometry and millimeter units without mesh faceting. STL and 3MF exports are also generated for local slicers and mesh-based DFM checks.

---

## 0. Local Reference Repository

Reference `/home/nicholas/git/nicholaswilde/tscircuit-boards` when scaffolding so `build123d-models` matches existing repository conventions:

- Copy `.github/FUNDING.yml` and `LICENSE` directly (updating any repo-specific references if needed).
- Mirror the structure, tone, and formatting of `README.md`, `AGENTS.md`, `Taskfile.yml`, `.github/workflows/ci.yml`, and `scripts/bootstrap.sh`.

---

## 1. Tech Stack & Conventions

- **Runtime & Packaging:** Python 3.12+ managed via `uv` (project-level `.venv/` and committed `uv.lock`)
- **CAD Engine:** `build123d` + `bd_warehouse` installed as project-level dependencies via `uv add`
- **Local Browser Preview (dual support):**
  - **`build123d-ocp-preview` (`ocp123d`)** *(default)* — starts a persistent `ocp_vscode` viewer at `http://127.0.0.1:3939/viewer` with recursive file-watch hot reload
  - **`yacv-server`** *(Yet Another CAD Viewer)* — browser-based GLTF/OCP viewer with topological entity inspection, measurements, clipping planes, and hot reload
- **Linting & Formatting:** `ruff` (Rust-based linter & formatter)
- **Testing & DFM Validation:** `pytest` + `trimesh`
- **Task Runner:** `Taskfile.yml` (2-space YAML indentation; 2-space Bash indentation; 4-space Python PEP 8)
- **Commits:** Conventional Commits (`feat:`, `fix:`, `chore:`, `test:`, `docs:`)
- **GitHub Repo Settings:**
  - Wiki disabled
  - Auto-delete head branches on merge
  - `.github/FUNDING.yml` included

---

## 2. Project Initialization with `uv`

Initialize the project and install `build123d` and tooling as **project-level dependencies** (never globally) so `uv` manages `pyproject.toml`, `uv.lock`, and `.venv/`:

```bash
uv init --python ">=3.12,<3.14"
uv add build123d bd-warehouse
uv add --dev build123d-ocp-preview ocp-vscode yacv-server pytest ruff trimesh
```

---

## 3. Directory Structure

```text
build123d-models/
├── .github/
│   ├── FUNDING.yml
│   └── workflows/
│       └── ci.yml
├── .gitignore
├── AGENTS.md
├── LICENSE
├── README.md
├── Taskfile.yml
├── pyproject.toml
├── uv.lock
├── scripts/
│   ├── bootstrap.sh
│   ├── export.py
│   └── preview.py
├── models/
│   ├── __init__.py
│   └── example_bracket/
│       ├── __init__.py
│       ├── model.py
│       └── test_model.py
└── tests/
    ├── __init__.py
    └── helpers.py
```

---

## 4. Core Configuration Files

### `pyproject.toml`

After running `uv add` / `uv add --dev`, ensure `pyproject.toml` includes the `pytest` and `ruff` tool sections:

```toml
[project]
name = "build123d-models"
version = "0.1.0"
description = "Code-first parametric CAD models built with build123d"
requires-python = ">=3.12,<3.14"
dependencies = [
  "build123d>=0.10.0",
  "bd-warehouse>=0.1.0",
]

[dependency-groups]
dev = [
  "build123d-ocp-preview>=0.1.0",
  "ocp-vscode>=2.6.0",
  "yacv-server>=0.9.0",
  "pytest>=8.3.0",
  "ruff>=0.9.0",
  "trimesh>=4.6.0",
]

[tool.pytest.ini_options]
testpaths = ["models", "tests"]
python_files = ["test_*.py"]

[tool.ruff]
line-length = 100
target-version = "py312"

[tool.ruff.lint]
select = ["E", "F", "I", "UP", "B", "SIM"]
```

### `.gitignore`

```gitignore
.venv/
__pycache__/
*.pyc
.pytest_cache/
.ruff_cache/
dist/
*.step
*.stp
*.stl
*.3mf
*.glb
```

### `Taskfile.yml`

```yaml
version: '3'

vars:
  MODEL: '{{.MODEL | default "example_bracket"}}'

tasks:
  setup:
    desc: Sync project-level Python dependencies via uv
    cmds:
      - uv sync --all-groups

  lint:
    desc: Run Ruff linter and format check
    cmds:
      - uv run ruff check .
      - uv run ruff format --check .

  lint:fix:
    desc: Auto-fix lint issues and format code
    cmds:
      - uv run ruff check --fix .
      - uv run ruff format .

  test:
    desc: Run geometry and DFM pytest suite
    cmds:
      - uv run pytest -v

  preview:
    desc: Start live browser preview via ocp123d (usage: task preview MODEL=example_bracket)
    cmds:
      - task: preview:ocp

  preview:ocp:
    desc: Start live browser preview with build123d-ocp-preview ([http://127.0.0.1:3939/viewer](http://127.0.0.1:3939/viewer))
    cmds:
      - VIEWER=ocp MODEL={{.MODEL}} uv run ocp123d -p . scripts/preview.py

  preview:yacv:
    desc: Start local browser preview with yacv-server (usage: task preview:yacv MODEL=example_bracket)
    cmds:
      - VIEWER=yacv MODEL={{.MODEL}} uv run python scripts/preview.py

  export:
    desc: Export STEP (primary for print services), 3MF, and STL artifacts
    cmds:
      - uv run python scripts/export.py {{.CLI_ARGS}}

  check:
    desc: Run full local verification (lint + test + export)
    cmds:
      - task: lint
      - task: test
      - task: export

  clean:
    desc: Remove generated build artifacts
    cmds:
      - rm -rf dist/ .pytest_cache/ .ruff_cache/
```

---

## 5. Scripts & Test Helpers

### `tests/helpers.py`

```python
from pathlib import Path
import tempfile

import trimesh
from build123d import Compound, Part, Shape, export_stl


def assert_valid_solid(shape: Shape, *, expected_solids: int = 1) -> None:
    """Assert the B-Rep shape is topologically valid with positive volume."""
    assert shape.is_valid, "B-Rep shape failed OpenCASCADE validity check"
    solids = shape.solids()
    assert len(solids) == expected_solids, (
        f"Expected {expected_solids} solid(s), found {len(solids)}"
    )
    assert shape.volume > 0, "Shape volume must be positive"


def assert_bounding_box(
    shape: Shape,
    *,
    x: tuple[float, float] | None = None,
    y: tuple[float, float] | None = None,
    z: tuple[float, float] | None = None,
) -> None:
    """Assert bounding-box dimensions (in mm) fall within expected min/max ranges."""
    size = shape.bounding_box().size
    if x is not None:
        assert x[0] <= size.X <= x[1], f"X size {size.X:.2f}mm outside {x}"
    if y is not None:
        assert y[0] <= size.Y <= y[1], f"Y size {size.Y:.2f}mm outside {y}"
    if z is not None:
        assert z[0] <= size.Z <= z[1], f"Z size {size.Z:.2f}mm outside {z}"


def assert_print_ready_mesh(
    shape: Shape,
    *,
    tolerance: float = 0.01,
    angular_tolerance: float = 0.1,
    max_build_volume: tuple[float, float, float] = (250.0, 250.0, 250.0),
) -> trimesh.Trimesh:
    """Export to STL and verify watertight manifold mesh and build-volume fit."""
    with tempfile.TemporaryDirectory() as tmp:
        stl_path = Path(tmp) / "check.stl"
        export_stl(
            shape,
            str(stl_path),
            tolerance=tolerance,
            angular_tolerance=angular_tolerance,
        )
        mesh = trimesh.load(stl_path, force="mesh")

    assert isinstance(mesh, trimesh.Trimesh), "Exported STL did not load as a single mesh"
    assert mesh.is_watertight, "Mesh is not watertight (non-manifold edges or holes detected)"
    assert mesh.is_winding_consistent, "Mesh has inconsistent face normals"
    assert mesh.volume > 0, "Mesh volume is non-positive (inverted normals)"

    extents = mesh.extents
    for axis, ext, limit in zip(("X", "Y", "Z"), extents, max_build_volume, strict=True):
        assert ext <= limit, f"{axis} extent {ext:.2f}mm exceeds {limit:.2f}mm build limit"

    return mesh


def assert_no_interference(part_a: Part | Compound, part_b: Part | Compound) -> None:
    """Assert two mating assembly parts do not overlap."""
    overlap = part_a.intersect(part_b)
    vol = overlap.volume if overlap else 0.0
    assert vol < 1e-3, f"Assembly interference detected: {vol:.4f} mm^3 overlap"
```

### `scripts/export.py`

```python
#!/usr/bin/env python3
from importlib import import_module
from pathlib import Path
import sys

from build123d import Mesher, export_step, export_stl

ROOT = Path(__file__).resolve().parent.parent
MODELS_DIR = ROOT / "models"
DIST_DIR = ROOT / "dist"


def discover_models() -> list[str]:
    return sorted(
        p.name
        for p in MODELS_DIR.iterdir()
        if p.is_dir() and (p / "model.py").exists() and not p.name.startswith("_")
    )


def export_model(name: str) -> None:
    module = import_module(f"models.{name}.model")
    shape = module.build()

    out_dir = DIST_DIR / name
    out_dir.mkdir(parents=True, exist_ok=True)

    # 1. STEP — primary submission format for 3D printing prototype services
    export_step(shape, str(out_dir / f"{name}.step"))

    # 2. High-res STL (for local slicers or services that require mesh input)
    export_stl(
        shape,
        str(out_dir / f"{name}.stl"),
        tolerance=0.01,
        angular_tolerance=0.1,
    )

    # 3. 3MF via Mesher
    mesher = Mesher()
    mesher.add_shape(shape)
    mesher.write(str(out_dir / f"{name}.3mf"))

    print(f"Exported {name} -> {out_dir} (submit {name}.step to 3D print services)")


def main() -> None:
    sys.path.insert(0, str(ROOT))
    targets = sys.argv[1:] or discover_models()
    for name in targets:
        export_model(name)


if __name__ == "__main__":
    main()
```

### `scripts/preview.py`

Supports both `build123d-ocp-preview` (`VIEWER=ocp`) and `yacv-server` (`VIEWER=yacv`):

```python
#!/usr/bin/env python3
from importlib import import_module
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))


def main() -> None:
    model_name = os.environ.get("MODEL", "example_bracket")
    viewer = os.environ.get("VIEWER", "ocp").lower()

    module = import_module(f"models.{model_name}.model")
    shape = module.build()

    if viewer == "yacv":
        from yacv_server import show as yacv_show

        yacv_show(shape, names=[model_name])
    elif viewer == "ocp":
        from ocp_vscode import show as ocp_show

        ocp_show(shape, names=[model_name], reset_camera=False)
    else:
        raise ValueError(f"Unsupported VIEWER={viewer!r}; expected 'ocp' or 'yacv'")


if __name__ == "__main__":
    main()
```

---

## 6. Example Model (`models/example_bracket/`)

### `models/example_bracket/model.py`

```python
from build123d import Align, Axis, Box, BuildPart, Cylinder, Locations, Mode, Part, fillet


def build(
    length: float = 60.0,
    width: float = 30.0,
    thickness: float = 6.0,
    hole_diameter: float = 4.4,  # M4 clearance hole
    hole_spacing: float = 40.0,
    corner_radius: float = 4.0,
) -> Part:
    """Parametric mounting bracket with two M4 clearance holes."""
    with BuildPart() as bracket:
        Box(length, width, thickness, align=(Align.CENTER, Align.CENTER, Align.MIN))
        fillet(bracket.edges().filter_by(Axis.Z), radius=corner_radius)
        with Locations([(-hole_spacing / 2, 0), (hole_spacing / 2, 0)]):
            Cylinder(
                radius=hole_diameter / 2,
                height=thickness,
                align=(Align.CENTER, Align.CENTER, Align.MIN),
                mode=Mode.SUBTRACT,
            )
    return bracket.part
```

### `models/example_bracket/test_model.py`

```python
from models.example_bracket.model import build
from tests.helpers import (
    assert_bounding_box,
    assert_print_ready_mesh,
    assert_valid_solid,
)


def test_bracket_geometry_and_dfm() -> None:
    model = build()
    assert_valid_solid(model, expected_solids=1)
    assert_bounding_box(model, x=(59.9, 60.1), y=(29.9, 30.1), z=(5.9, 6.1))
    assert_print_ready_mesh(model)
```

---

## 7. CI Workflow (`.github/workflows/ci.yml`)

```yaml
name: CI

on:
  push:
    branches: [main]
  pull_request:

jobs:
  verify:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Install uv
        uses: astral-sh/setup-uv@v5

      - name: Install project dependencies
        run: uv sync --locked --all-groups

      - name: Lint & format check
        run: |
          uv run ruff check .
          uv run ruff format --check .

      - name: Run geometry & DFM tests
        run: uv run pytest -v

      - name: Export STEP, 3MF, and STL artifacts
        run: uv run python scripts/export.py

      - name: Upload CAD artifacts
        uses: actions/upload-artifact@v4
        with:
          name: cad-exports
          path: dist/
```

---

## 8. `AGENTS.md` (Instructions for `agy`)

```markdown
# AGENTS.md

## Project Overview
This repository contains parametric 3D CAD solid models written in Python using `build123d` for 3D printing prototype services.

## Tooling & Command Rules
- Prefix shell commands with `rtk` when running test, lint, git, or build commands.
- Manage all Python dependencies at the project level via `uv add` / `uv add --dev` and `uv sync --all-groups` (never install packages globally or invoke system `python`/`pip`).
- Use `uv run` for all Python execution.
- Use `Taskfile.yml` targets where available (`task lint`, `task lint:fix`, `task test`, `task preview`, `task preview:ocp`, `task preview:yacv`, `task export`, `task check`).

## Modeling & TDD Workflow
1. Create every new model under `models/<model_name>/model.py` exposing a `build(...) -> Part | Compound` function with typed millimeter parameters.
2. Write `models/<model_name>/test_model.py` using `tests/helpers.py`:
   - Always call `assert_valid_solid(model)`
   - Always call `assert_bounding_box(...)` for critical dimensions
   - Always call `assert_print_ready_mesh(model)` to guarantee watertight manifold export
   - For multi-part assemblies, call `assert_no_interference(part_a, part_b)`
3. Follow 3D printing DFM best practices:
   - All units in millimeters (mm)
   - Minimum wall thickness >= 1.2 mm (FDM) or >= 1.0 mm (SLA/MJF) unless explicitly specified
   - Add 0.2–0.3 mm radial clearance on mating/sliding fits and standard fastener clearance holes
   - Prefer `bd_warehouse` for printable threads and standard hardware
4. **Local Browser Preview:** Support both `task preview:ocp MODEL=<name>` (`build123d-ocp-preview` / `ocp123d`) and `task preview:yacv MODEL=<name>` (`yacv-server`).
5. **Prototype Service Exports:** Always generate and recommend **STEP (`.step`)** files (`dist/<model_name>/<model_name>.step`) when submitting models to 3D printing prototype services.
6. Run `task check` before finishing any task.

## Git & Repository Standards
- Use Conventional Commits (`feat:`, `fix:`, `chore:`, `test:`, `docs:`).
- Commit `uv.lock`; never commit `.venv/`, `dist/`, or raw `.step`/`.stl`/`.3mf` exports.
- Indentation: 4 spaces for Python (enforced by Ruff), 2 spaces for YAML and Bash scripts.
```

---

## 9. Bootstrap Script (`scripts/bootstrap.sh`)

```bash
#!/usr/bin/env bash
set -euo pipefail

REPO_NAME="${1:-build123d-models}"

gh repo create "nicholaswilde/${REPO_NAME}" \
  --private \
  --source=. \
  --remote=origin \
  --disable-wiki

gh repo edit "nicholaswilde/${REPO_NAME}" \
  --delete-branch-on-merge

uv sync --all-groups
task check
```

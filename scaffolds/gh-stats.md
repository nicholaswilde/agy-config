# Project Specification: `gh-stats` (Catppuccin Mocha GitHub Analytics Dashboard)

## Overview

Build `gh-stats`, a zero-build, static GitHub Pages dashboard that tracks and visualizes long-term analytics across multiple GitHub repositories—plus firmware install counts from `nicholaswilde/esp32-web-flasher`. Because GitHub's Traffic API only retains 14 days of views, clones, referrers, and popular paths, a daily GitHub Action fetches metrics via the GitHub REST API (and the optional Cloudflare Worker flash-stats endpoint), merges them into a persistent JSON file, and commits the updated data back to the repository.

Key capabilities:

1. **Automatic repository discovery** for a GitHub user account (with fork/archive/name exclusions) alongside explicit repo lists and a `task add-repo` helper.

2. **Client-side AES-256-GCM encryption** (optional) so traffic metrics can be stored safely in a public repo and unlocked in the browser with a passphrase.

3. **One-time historical star backfill** (`--backfill-stars`) using GitHub's Stargazers timestamp API.

4. **ESP32 Web Flasher tracking (`worker/`):** A lightweight Cloudflare Worker + D1 database that records firmware flashes by repository and version, pulled daily by `collect.py`.

5. **Rich UX:** Catppuccin Mocha default with Latte light-mode toggle, sortable/searchable repo overview, expandable release assets & flasher versions, period-over-period KPI deltas, and URL state sync.

6. **Tooling & CI/CD (matching `esp32-web-flasher`):** `Taskfile.yml` (`go-task`), `uv` + `pyproject.toml` + `pytest`, Playwright E2E tests, Docker + `compose.yaml`, dedicated `pages.yml` artifact deployment, concurrency guard, and automated GitHub Issue alerts on workflow failure.

## Reference Repositories (Read-Only)

1. **Analytics & encryption UX:** `/home/nicholas/git/HijelHub/HijelHub_Dashboard`

   * Inspect as a read-only reference for dashboard layout, chart ergonomics, client-side AES-256-GCM unlock UX, and collection workflow patterns. Do not modify any files or copy its branding/`theme.json`.

2. **Repo shape, tooling & visual identity:** `/home/nicholas/git/nicholaswilde/esp32-web-flasher`

   * Inspect as a read-only reference for `Taskfile.yml`, `pyproject.toml`, `compose.yaml`, `playwright.config.js`, GitHub Actions workflows, and Catppuccin Mocha CSS tokens. Do not modify any files in this repository.

## Technical Constraints & Style

* **Frontend:** Zero-build static `index.html`, `style.css`, and `app.js` using vanilla HTML5/CSS/JS, Chart.js v4 (via CDN), and the browser's native Web Crypto API (`crypto.subtle`) for decryption. No bundler required.

* **Python (`uv` + `pyproject.toml`):** Python 3.12+ managed via `uv`. Runtime scripts use standard library modules plus `cryptography` (for AES-256-GCM). Dev dependencies include `pytest` and `pytest-cov`.

* **Frontend E2E Tests:** Playwright (`package.json`, `playwright.config.js`, `tests/e2e/`).

* **Task Runner:** `Taskfile.yml` (`go-task`) as the primary developer entrypoint.

* **Cloudflare Worker (`worker/`):** Vanilla ES module (`src/index.js`) with Cloudflare D1 and Wrangler (`wrangler.jsonc`).

* **Formatting:** Use **2-space indentation** across all files (Python, HTML, CSS, JS, JSON, YAML, SQL, Dockerfile).

* **Theme:** Catppuccin Mocha (default) with Catppuccin Latte light-mode toggle.

## Directory Structure

Create the following files:

```text
gh-stats/
├── .github/
│   └── workflows/
│       ├── collect.yml
│       ├── pages.yml
│       └── test.yml
├── scripts/
│   ├── add_repo.py
│   ├── collect.py
│   └── mock_data.py
├── tests/
│   ├── e2e/
│   │   └── dashboard.spec.js
│   └── test_collect.py
├── worker/
│   ├── src/
│   │   └── index.js
│   ├── .dev.vars.example
│   ├── package.json
│   ├── schema.sql
│   └── wrangler.jsonc
├── data/
│   └── .gitkeep
├── .dockerignore
├── .gitignore
├── .nojekyll
├── app.js
├── compose.yaml
├── config.json
├── Dockerfile
├── index.html
├── LICENSE
├── package.json
├── playwright.config.js
├── pyproject.toml
├── README.md
├── style.css
└── Taskfile.yml

```

## File Specifications

### 1. `Taskfile.yml` (`go-task`)

Provide the following tasks mirroring `esp32-web-flasher`:

* `setup`: Run `uv sync --dev`, `npm install`, and `npx playwright install --with-deps chromium`.

* `collect`: Run `uv run python scripts/collect.py {{.CLI_ARGS}}`.

* `mock`: Run `uv run python scripts/mock_data.py {{.CLI_ARGS}}`.

* `add-repo`: Run `uv run python scripts/add_repo.py {{.CLI_ARGS}}` (e.g., `task add-repo -- owner/repo`).

* `serve`: Start a local Python HTTP server on port `8000` (`uv run python -m http.server 8000`).

* `test:python`: Run `uv run pytest -v`.

* `test:e2e`: Run `npx playwright test`.

* `test`: Run both `test:python` and `test:e2e`.

* `docker:build`: Build the Docker image (`docker compose build`).

* `docker:up`: Start the container (`docker compose up -d`).

* `docker:down`: Stop the container (`docker compose down`).

* `docker:logs`: Tail container logs (`docker compose logs -f`).

* `docker:test`: Build and verify the container responds with HTTP 200 on `/index.html`, then tear down.

* `worker:dev`: Run `npm run dev` inside `worker/`.

* `worker:deploy`: Run `npm run deploy` inside `worker/`.

### 2. `pyproject.toml`

* `name = "gh-stats"`, `requires-python = ">=3.12"`.

* `dependencies = ["cryptography>=44.0.0"]`.

* `[dependency-groups]` `dev = ["pytest>=8.0.0", "pytest-cov>=6.0.0"]`.

* `[tool.pytest.ini_options]` configured with `testpaths = ["tests"]`.

### 3. `package.json` & `playwright.config.js` (Root)

* `package.json`: `"private": true`, `devDependencies: { "@playwright/test": "^1.50.0" }`, script `"test:e2e": "playwright test"`.

* `playwright.config.js`:

  * `testDir: "./tests/e2e"`

  * `webServer`: automatically starts `python3 -m http.server 8000` on `http://localhost:8000` (with `reuseExistingServer: !process.env.CI`).

  * Default browser project: Chromium.

### 4. `config.json`

```json
{
  "title": "gh-stats",
  "auto_discover": {
    "enabled": false,
    "username": "your-username",
    "include_private": false,
    "exclude_forks": true,
    "exclude_archived": true,
    "exclude_repos": []
  },
  "repos": [
    "owner/repo-one",
    "owner/repo-two"
  ]
}

```

### 5. `scripts/`

#### `scripts/add_repo.py`

* Accepts one or more `owner/repo` arguments via `argparse`.

* Validates format (`owner/repo`), adds any missing entries to `config.json` (sorted, deduplicated, 2-space indent, trailing newline), and prints what was added.

#### `scripts/collect.py`

Standalone collector that reads `config.json`, discovers/resolves target repos, queries the GitHub REST API (`https://api.github.com`, `X-GitHub-Api-Version: 2022-11-28`) and optional flash-stats Worker, and merges results into `data/stats.json`.

* **CLI Flags (`argparse`):**

  * `--backfill-stars`: Paginates `/repos/{repo}/stargazers?per_page=100&page=N` with `Accept: application/vnd.github.star+json`, aggregates cumulative star counts by `starred_at` date (`YYYY-MM-DD`), and backfills `history[day]["stars"]` without overwriting existing non-star fields.

* **Environment Variables:**

  * `GH_TOKEN`: GitHub Personal Access Token (`Authorization: Bearer <token>`).

  * `DASHBOARD_PASSPHRASE` *(optional)*: Enables AES-256-GCM encryption/decryption of `data/stats.json`.

  * `FLASHER_STATS_URL` *(optional)*: Full URL to the Worker's `/stats` endpoint.

  * `FLASHER_STATS_TOKEN` *(optional)*: Bearer token for `FLASHER_STATS_URL`.

* **Repository Discovery:**

  * Expose pure helper `filter_discovered_repos(raw_repos, auto_cfg)` for `pytest`.

  * Combine `config.get("repos", [])` with discovered repos when `auto_discover.enabled` is `true` (`/user/repos?affiliation=owner` if `include_private`, else `/users/{username}/repos?type=owner`).

  * Filter out forks, archived repos, and `exclude_repos` (matching short name or `full_name`). Deduplicate and sort.

* **Encryption / Decryption (`DASHBOARD_PASSPHRASE`):**

  * Expose `encrypt_payload(data, passphrase)` and `decrypt_payload(envelope, passphrase)`.

  * Use `PBKDF2-SHA256` (250,000 iterations, 16-byte random salt, 32-byte key) + `AESGCM` (12-byte random IV).

  * Envelope JSON format:

    ```json
    {
      "encrypted": true,
      "title": "gh-stats",
      "updated_at": "2026-01-01T00:30:00Z",
      "kdf": "PBKDF2-SHA256",
      "iterations": 250000,
      "salt": "<base64>",
      "iv": "<base64>",
      "ciphertext": "<base64>"
    }
    
    ```

* **Metrics Collection (per repo):**

  * Exit non-zero if authentication returns HTTP 401 or if all repos fail (so CI failure alerts trigger); otherwise log warnings to `stderr` and continue.

  * Metadata (`/repos/{repo}`): `full_name`, `description`, `language`, `html_url`, `stargazers_count`, `forks_count`, `open_issues_count`.

  * Releases (`/repos/{repo}/releases?per_page=100&page=N`): paginated `tag`, `name`, `published_at` (`YYYY-MM-DD`), `downloads`, `assets` (`[{ name, downloads }]`), and grand `total_downloads`.

  * Daily snapshot in `history[today]` (`stars`, `forks`, `open_issues`, `downloads`).

  * Traffic views (`/traffic/views`), clones (`/traffic/clones`), top referrers (`/traffic/popular/referrers`), and popular paths (`/traffic/popular/paths`).

* **Flasher Stats Collection (optional):**

  * Fetch `FLASHER_STATS_URL` with `Authorization: Bearer <FLASHER_STATS_TOKEN>` and store under `data["flasher"]` with date keys sorted chronologically. On failure, warn and preserve existing `data["flasher"]`.

#### `scripts/mock_data.py`

* Generates realistic sample analytics for 4 mock repositories (default `--days 90`) including releases/assets, referrers, popular paths, traffic spikes, star/fork growth, and `flasher` install data across repos and firmware versions.

* Supports `--passphrase <secret>` (or `DASHBOARD_PASSPHRASE` env var) and `--output <path>` (default `data/stats.json`).

### 6. `worker/` (Cloudflare Worker + D1 Flash Tracker)

* **`worker/package.json`:** `"private": true`, scripts `dev` / `deploy`, `devDependencies: { "wrangler": "^4.0.0" }`.

* **`worker/.dev.vars.example`:**

  ```dotenv
  # Copy to worker/.dev.vars for local `wrangler dev` testing (gitignored)
  STATS_API_TOKEN=replace-with-local-dev-token
  
  ```

* **`worker/wrangler.jsonc`:** Name `"flash-stats"`, main `"src/index.js"`, compatibility date `"2026-01-01"`, D1 binding `"DB"` (`database_name: "flash-stats"`, `database_id: "REPLACE_WITH_D1_DATABASE_ID"`), vars `ALLOWED_ORIGINS` (`"https://nicholaswilde.io,https://nicholaswilde.github.io"`) and `ALLOWED_OWNER` (`"nicholaswilde"`), and commented custom domain `routes` example.

* **`worker/schema.sql`:**

  ```sql
  CREATE TABLE IF NOT EXISTS flash_events (
    day TEXT NOT NULL,
    repo TEXT NOT NULL,
    version TEXT NOT NULL,
    count INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (day, repo, version)
  );
  
  CREATE INDEX IF NOT EXISTS idx_flash_events_repo ON flash_events (repo);
  
  ```

* **`worker/src/index.js`:**

  * CORS handling via `env.ALLOWED_ORIGINS`.

  * `POST /event`: accepts `application/json` or `text/plain` (`navigator.sendBeacon`), validates `repo` against `ALLOWED_OWNER` and `version` (`<= 64` chars), upserts into `flash_events` for current UTC day, returns `204`.

  * `GET /stats`: requires `Authorization: Bearer <STATS_API_TOKEN>`, returns aggregated `{ total_flashes, daily, by_repo }`.

### 7. Frontend (`index.html`, `style.css`, `app.js`)

Zero-build static app split cleanly across three files with inline SVG favicon (Catppuccin Mauve bar-chart icon).

* **`style.css`:**

  * Catppuccin Mocha variables on `:root` and Catppuccin Latte on `[data-theme="latte"]`.

  * Responsive layout matching `esp32-web-flasher`'s clean card aesthetic.

* **`index.html`:**

  * Links `./style.css`, Chart.js v4 CDN, and `./app.js` (`defer`).

  * Header controls: repo dropdown (`All Repositories` + individual repos), date range buttons (`14d`, `30d` default, `90d`, `All`), theme toggle (Mocha / Latte), and **Lock** button (shown when encrypted).

  * Unlock overlay card (shown when `data/stats.json` has `"encrypted": true`).

  * 5–6 KPI cards with period-over-period deltas: Stars (`--yellow`), Forks (`--blue`), Release Downloads (`--peach`), Views (`--mauve`), Clones (`--green`), and Web Flashes (`--teal`, when `data.flasher` is present).

  * Charts: Traffic (Views, Unique Views, Clones, Unique Clones), Growth (Stars, Forks, Downloads), and optional Web Flashes daily chart.

  * Tables: Sortable/searchable Repositories Overview (in All view), ESP32 Web Flasher Installs (expandable by version), Top Referrers, Popular Paths, and Releases (expandable by asset).

* **`app.js`:**

  * Fetches `./data/stats.json` (`cache: "no-store"`), handles empty state, plaintext, and client-side Web Crypto decryption (`sessionStorage` caching for passphrase).

  * Persists theme in `localStorage` (`gh_stats_theme`) and re-renders Chart.js instances on toggle.

  * Syncs `repo` and `range` with `URLSearchParams` via `history.replaceState`.

### 8. Tests (`tests/`)

* **`tests/test_collect.py` (`pytest`):**

  * `filter_discovered_repos` (forks, archived, `exclude_repos` short/full names).

  * Chronological date-key sorting and non-destructive history merging.

  * `encrypt_payload` / `decrypt_payload` round-trip and wrong-passphrase error handling.

  * `add_repo.py` config mutation (deduplication, validation).

* **`tests/e2e/dashboard.spec.js` (`Playwright`):**

  * Intercepts `./data/stats.json` via `page.route()` to test:

    1. Empty state when `stats.json` returns 404.

    2. Plaintext dashboard rendering (KPI values, repo filtering, overview table sorting/search, expandable release assets & flasher versions, Mocha ↔ Latte toggle).

    3. Encrypted payload unlock screen (rejects wrong passphrase with error message, unlocks with valid payload, Lock button re-locks).

### 9. GitHub Actions Workflows (`.github/workflows/`)

* **`collect.yml` (`Collect GitHub Analytics`):**

  * Triggers: daily cron (`30 0 * * *`) + `workflow_dispatch` (`backfill_stars` boolean input).

  * Concurrency group `collect-analytics` (`cancel-in-progress: false`).

  * Permissions: `contents: write`, `issues: write`.

  * Uses `astral-sh/setup-uv@v5` and runs `uv run python scripts/collect.py` with `GH_TOKEN`, `DASHBOARD_PASSPHRASE`, `FLASHER_STATS_URL`, `FLASHER_STATS_TOKEN`.

  * Commits `data/stats.json` if changed.

  * On `if: failure()`: opens an issue labeled `analytics-alert` if one is not already open.

* **`pages.yml` (`Deploy to GitHub Pages`):**

  * Triggers: `push` to `main` (on `index.html`, `style.css`, `app.js`, `data/stats.json`, `.github/workflows/pages.yml`), `workflow_run` on `Collect GitHub Analytics` success, and `workflow_dispatch`.

  * Publishes `_site/` containing only `index.html`, `style.css`, `app.js`, `.nojekyll`, and `data/stats.json` via `actions/upload-pages-artifact@v3` + `actions/deploy-pages@v4`.

* **`test.yml` (`Test`):**

  * Triggers: `push` and `pull_request` to `main`.

  * Runs `uv sync --dev` → `uv run pytest -v --cov=scripts`, plus `npm ci` → `npx playwright install --with-deps chromium` → `npx playwright test`.

### 10. Docker & Supporting Files

* **`Dockerfile`:** Minimal `nginx:alpine` copying `index.html`, `style.css`, `app.js`, and `data/` into `/usr/share/nginx/html/`.

* **`compose.yaml`:** Builds `.` and exposes `8080:80`, mounting `./data:/usr/share/nginx/html/data:ro` and `./config.json:/usr/share/nginx/html/config.json:ro`.

* **`.dockerignore`:** Excludes `.git/`, `.github/`, `.env`, `.env.*`, `.venv/`, `__pycache__/`, `node_modules/`, `_site/`, `scripts/`, `tests/`, `worker/`, `SPEC.md`, `README.md`.

* **`.gitignore`:** Excludes `__pycache__/`, `*.pyc`, `.venv/`, `.env`, `.env.*`, `.DS_Store`, `_site/`, `node_modules/`, `playwright-report/`, `test-results/`, `worker/node_modules/`, `worker/.wrangler/`, `worker/.dev.vars`.

* **`.nojekyll`:** Empty file.

* **`LICENSE`:** Apache-2.0 License.

* **`README.md`:** Status badges (`collect.yml`, `pages.yml`, `test.yml`), `task` usage (`task setup`, `task mock`, `task serve`, `task test`, `task docker:up`), PAT & GitHub Pages setup, Cloudflare Worker CLI setup (`npx wrangler login --device --browser=false`, `worker/.dev.vars`, D1 provisioning, `STATS_API_TOKEN`), and the `navigator.sendBeacon` snippet for `esp32-web-flasher`.

## Verification Checklist

Before finishing, verify:

* [ ] `uv run pytest -v` passes all Python tests.

* [ ] `npx playwright test` passes all E2E browser tests (empty state, plaintext, encrypted unlock).

* [ ] `uv run python scripts/mock_data.py` generates a valid `data/stats.json` (including `flasher` data).

* [ ] `config.json`, `package.json`, and `worker/package.json` are valid JSON; `Taskfile.yml`, `compose.yaml`, and all `.github/workflows/*.yml` are valid YAML.

* [ ] `node --check app.js && node --check worker/src/index.js` passes with no syntax errors.

* [ ] `.gitignore` and `.dockerignore` exclude `.env`, `.env.*`, and `worker/.dev.vars`.

* [ ] All files use 2-space indentation.

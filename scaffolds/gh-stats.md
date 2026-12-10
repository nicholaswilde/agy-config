# Project Specification: `gh-stats` (Catppuccin Mocha GitHub Analytics Dashboard)

## Overview
Build `gh-stats`, a zero-build, static GitHub Pages dashboard that tracks and visualizes long-term analytics across multiple GitHub repositories—plus firmware install counts from `nicholaswilde/esp32-web-flasher`. Because GitHub's Traffic API only retains 14 days of views, clones, referrers, and popular paths, a daily GitHub Action fetches metrics via the GitHub REST API (and the optional Cloudflare Worker flash-stats endpoint), merges them into a persistent JSON file, and commits the updated data back to the repository.

Key capabilities:
1. **Automatic repository discovery** for a GitHub user account (with fork/archive/name exclusions) alongside explicit repo lists.
2. **Client-side AES-256-GCM encryption** (optional) so traffic metrics can be stored safely in a public repo and unlocked in the browser with a passphrase.
3. **One-time historical star backfill** (`--backfill-stars`) using GitHub's Stargazers timestamp API.
4. **ESP32 Web Flasher tracking (`worker/`):** A lightweight Cloudflare Worker + D1 database that records firmware flashes by repository and version, pulled daily by `collect.py`.
5. **Rich UX:** Catppuccin Mocha default with Latte light-mode toggle, sortable/searchable repo overview, expandable release assets & flasher versions, period-over-period KPI deltas, and URL state sync.
6. **CI/CD & Packaging:** Dedicated `pages.yml` artifact deployment (publishing only `index.html` and `data/stats.json`), automated `unittest` CI, concurrency guard, automated GitHub Issue alerts on workflow failure, a local mock data generator, and an optional `nginx:alpine` `Dockerfile`.

## Reference Repository (Read-Only)
A local clone of `HijelHub_Dashboard` is available at `/home/nicholas/git/HijelHub/HijelHub_Dashboard`.

**How to use it:**
- Inspect it as a **read-only reference** for dashboard layout, chart ergonomics, client-side AES-256-GCM unlock UX, and GitHub Actions workflow patterns.
- **Do not modify** any files in `/home/nicholas/git/HijelHub/HijelHub_Dashboard`.
- **Do not copy** its branding, `theme.json` architecture, or unused dependencies—implement `gh-stats` cleanly from scratch following the exact directory structure, Catppuccin Mocha/Latte palette, 2-space indentation, and zero-build constraints defined below.

## Technical Constraints & Style
- **Frontend:** Single-file static `index.html` using vanilla HTML/CSS/JS, Chart.js v4 (via CDN), and the browser's native Web Crypto API (`crypto.subtle`) for decryption. No build step, no bundler, no Node.js required for the dashboard itself.
- **Collector, Mock Generator & Tests:** Python 3.12+ using the standard library (`urllib.request`, `json`, `pathlib`, `datetime`, `os`, `sys`, `base64`, `hashlib`, `secrets`, `argparse`, `random`, `unittest`) plus `cryptography` (only imported/required when `DASHBOARD_PASSPHRASE` is set).
- **Cloudflare Worker (`worker/`):** Vanilla ES module (`src/index.js`) with Cloudflare D1 and Wrangler (`wrangler.jsonc`). No third-party runtime dependencies.
- **Formatting:** Use **2-space indentation** across all files (Python, HTML, CSS, JS, JSON, YAML, SQL, Dockerfile).
- **Theme:** Catppuccin Mocha (default) with Catppuccin Latte light-mode toggle.

---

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
│   ├── collect.py
│   └── mock_data.py
├── tests/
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
├── config.json
├── Dockerfile
├── index.html
├── LICENSE
└── README.md
```

---

## File Specifications

### 1. `config.json`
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

### 2. `worker/` (Cloudflare Worker + D1 Flash Tracker)
Tracks firmware installs from `nicholaswilde/esp32-web-flasher` by `repo`, `version`, and UTC `day`.

#### `worker/package.json`
- Minimal `package.json` with `"private": true`, scripts (`"dev": "wrangler dev"`, `"deploy": "wrangler deploy"`), and `devDependencies: { "wrangler": "^4.0.0" }`.

#### `worker/.dev.vars.example`
```ini
# Copy to worker/.dev.vars for local `wrangler dev` testing (gitignored)
STATS_API_TOKEN=replace-with-local-dev-token
```

#### `worker/wrangler.jsonc`
- Name: `"flash-stats"`
- Main: `"src/index.js"`
- Compatibility date: `"2026-01-01"`
- `d1_databases`: binding `"DB"`, `database_name: "flash-stats"`, `database_id: "REPLACE_WITH_D1_DATABASE_ID"`
- `vars`:
  - `ALLOWED_ORIGINS`: `"https://nicholaswilde.io,https://nicholaswilde.github.io"`
  - `ALLOWED_OWNER`: `"nicholaswilde"` *(rejects arbitrary repo strings not belonging to this owner)*
- Commented `routes` example for custom domain (`flash-stats.nicholaswilde.io`).

#### `worker/schema.sql`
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

#### `worker/src/index.js`
- Handle CORS preflight (`OPTIONS`) using `env.ALLOWED_ORIGINS`.
- **`POST /event`:**
  - Parse JSON body (`{ repo, version }`). Also accept `text/plain` content-type (since `navigator.sendBeacon` may send `text/plain` to avoid CORS preflight).
  - Validate `repo` matches `^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$` and starts with `${env.ALLOWED_OWNER}/` (if `ALLOWED_OWNER` is set).
  - Validate `version` is a non-empty string (`<= 64` chars, defaulting to `"unknown"` if omitted).
  - Compute UTC `day` (`YYYY-MM-DD`).
  - Upsert into D1:
    ```sql
    INSERT INTO flash_events (day, repo, version, count)
    VALUES (?1, ?2, ?3, 1)
    ON CONFLICT(day, repo, version) DO UPDATE SET count = count + 1
    ```
  - Return `204 No Content` with CORS headers.
- **`GET /stats`:**
  - Require `Authorization: Bearer <token>` matching `env.STATS_API_TOKEN` (return `401 Unauthorized` if missing/invalid).
  - Query `SELECT day, repo, version, count FROM flash_events ORDER BY day ASC`.
  - Aggregate and return JSON:
    ```json
    {
      "total_flashes": 142,
      "daily": { "2026-12-08": 5 },
      "by_repo": {
        "nicholaswilde/cyd-weather-station": {
          "total": 85,
          "daily": { "2026-12-08": 3 },
          "versions": { "v0.1.39": 40, "v0.1.38": 45 }
        }
      }
    }
    ```
- Return `404 Not Found` for all other routes.

### 3. `scripts/collect.py`
Standalone collector that reads `config.json`, discovers/resolves target repos, queries the GitHub REST API (`https://api.github.com`, `X-GitHub-Api-Version: 2022-11-28`) and optional flash-stats Worker, and merges results into `data/stats.json`.

**CLI Flags (`argparse`):**
- `--backfill-stars`: One-time mode that paginates `/repos/{repo}/stargazers?per_page=100&page=N` with header `Accept: application/vnd.github.star+json`, aggregates cumulative star counts by `starred_at` date (`YYYY-MM-DD`), and backfills `history[day]["stars"]` without overwriting existing non-star fields.

**Environment Variables:**
- `GH_TOKEN`: GitHub Personal Access Token (`Authorization: Bearer <token>`).
- `DASHBOARD_PASSPHRASE` *(optional)*: If non-empty, `data/stats.json` is encrypted with AES-256-GCM before writing and decrypted before loading existing history.
- `FLASHER_STATS_URL` *(optional)*: Full URL to the Worker's `/stats` endpoint (e.g., `https://flash-stats.nicholaswilde.io/stats`).
- `FLASHER_STATS_TOKEN` *(optional)*: Bearer token for `FLASHER_STATS_URL`.

**Repository Discovery:**
- Expose a pure helper `filter_discovered_repos(raw_repos, auto_cfg)` for unit testing.
- Start with `config.get("repos", [])`.
- If `config.get("auto_discover", {}).get("enabled")` is `true`:
  - If `include_private` is `true`, paginate `/user/repos?affiliation=owner&per_page=100&page=N`.
  - Otherwise, paginate `/users/{username}/repos?type=owner&per_page=100&page=N`.
  - Filter out repositories where `fork` is true (if `exclude_forks`), `archived` is true (if `exclude_archived`), or whose `name` or `full_name` is in `exclude_repos`.
- Deduplicate and sort the combined list of `owner/repo` strings.

**Encryption / Decryption (`DASHBOARD_PASSPHRASE`):**
- Expose reusable helper functions `encrypt_payload(data, passphrase)` and `decrypt_payload(envelope, passphrase)` so `scripts/mock_data.py` and `tests/test_collect.py` can import them.
- When loading `data/stats.json`:
  - If the file contains `"encrypted": true`, require `DASHBOARD_PASSPHRASE` (exit non-zero with a clear error if missing) and decrypt before merging.
- When saving `data/stats.json`:
  - If `DASHBOARD_PASSPHRASE` is set:
    - Derive a 32-byte key via `hashlib.pbkdf2_hmac("sha256", passphrase.encode("utf-8"), salt, 250000, dklen=32)` using a fresh 16-byte random `salt`.
    - Encrypt UTF-8 JSON bytes with `cryptography.hazmat.primitives.ciphers.aead.AESGCM(key).encrypt(iv, plaintext, None)` using a fresh 12-byte random `iv`.
    - Write the envelope JSON:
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
  - Otherwise, write plaintext JSON directly.

**Metrics Collection (per repo):**
- Gracefully handle HTTP errors (log warnings to `stderr` and continue; exit non-zero if all repos fail or if authentication returns HTTP 401 so CI failure alerts trigger).
- **Metadata (`/repos/{repo}`):** `full_name`, `description`, `language`, `html_url`, `stargazers_count`, `forks_count`, `open_issues_count`.
- **Releases (`/repos/{repo}/releases?per_page=100&page=N`):** Paginate all releases. Store `tag`, `name`, `published_at` (`YYYY-MM-DD`), `downloads`, and `assets` (`[{ name, downloads }]`). Compute grand `total_downloads`.
- **Daily History Snapshot:** Record today's UTC date (`YYYY-MM-DD`) in `history[today]` with `stars`, `forks`, `open_issues`, and `downloads`.
- **Traffic Views (`/repos/{repo}/traffic/views`):** Merge daily `{ count, uniques }` keyed by `YYYY-MM-DD` into `views`.
- **Traffic Clones (`/repos/{repo}/traffic/clones`):** Merge daily `{ count, uniques }` keyed by `YYYY-MM-DD` into `clones`.
- **Top Referrers (`/repos/{repo}/traffic/popular/referrers`):** Store rolling 14-day list of `{ referrer, count, uniques }`.
- **Popular Paths (`/repos/{repo}/traffic/popular/paths`):** Store rolling 14-day list of `{ path, title, count, uniques }`.

**Flasher Stats Collection (optional):**
- If `FLASHER_STATS_URL` is set, perform a `GET` request with `Authorization: Bearer <FLASHER_STATS_TOKEN>` (if token is provided).
- On success, store the returned object under `data["flasher"]` (with date-keyed `daily` dicts sorted chronologically). On failure, log a warning to `stderr` and preserve any existing `data["flasher"]` entry.
- Sort all date-keyed dictionaries chronologically before writing `data/stats.json` (UTF-8, 2-space indent, trailing newline).
- Update root `updated_at` with current UTC ISO-8601 timestamp (`YYYY-MM-DDTHH:MM:SSZ`).

### 4. `scripts/mock_data.py`
Local development utility that generates 90 days of realistic sample analytics for 4 mock repositories (with varied languages, releases/assets, referrers, popular paths, traffic spikes, steady star/fork growth, **and** realistic `flasher` install data across repos and firmware versions) and writes to `data/stats.json`.
- Supports `--passphrase <secret>` (or `DASHBOARD_PASSPHRASE` env var) to test encrypted mode locally using `encrypt_payload` from `scripts/collect.py`.
- Supports `--days <N>` (default `90`).

### 5. `tests/test_collect.py`
Standard-library `unittest` suite covering:
- `filter_discovered_repos` (fork exclusion, archive exclusion, `exclude_repos` by short name and full name).
- Chronological date-key sorting and history merging without clobbering prior days.
- `encrypt_payload` / `decrypt_payload` round-trip (skip cleanly if `cryptography` is not installed locally, or run when installed in CI) and wrong-passphrase failure handling.

### 6. GitHub Actions Workflows

#### `.github/workflows/collect.yml`
- **Name:** `Collect GitHub Analytics`
- **Triggers:**
  - `schedule`: `cron: "30 0 * * *"`
  - `workflow_dispatch`: with optional boolean input `backfill_stars` (default `false`)
- **Concurrency:**
  ```yaml
  concurrency:
    group: collect-analytics
    cancel-in-progress: false
  ```
- **Permissions:** `contents: write`, `issues: write`.
- **Steps:**
  1. `actions/checkout@v4`
  2. `actions/setup-python@v5` (Python `3.12`)
  3. Conditionally install `cryptography` if `secrets.DASHBOARD_PASSPHRASE` is non-empty.
  4. Run `python scripts/collect.py` (appending `--backfill-stars` if `inputs.backfill_stars == true`) with:
     - `GH_TOKEN: ${{ secrets.GHTRAFFIC_TOKEN }}`
     - `DASHBOARD_PASSPHRASE: ${{ secrets.DASHBOARD_PASSPHRASE }}`
     - `FLASHER_STATS_URL: ${{ secrets.FLASHER_STATS_URL }}`
     - `FLASHER_STATS_TOKEN: ${{ secrets.FLASHER_STATS_TOKEN }}`
  5. Configure git (`github-actions[bot]`), stage `data/stats.json`, and commit/push only if `git diff --staged --quiet` detects changes.
  6. **Failure Alert (`if: failure()`):** Use `actions/github-script@v7` to check for an existing open issue labeled `analytics-alert`; if none exists, create one titled `"Analytics collection failed"` with a link to the failed workflow run and a reminder to check `GHTRAFFIC_TOKEN` expiration.

#### `.github/workflows/pages.yml`
- **Name:** `Deploy to GitHub Pages`
- **Triggers:**
  - `push` to `main` (paths: `index.html`, `data/stats.json`, `.github/workflows/pages.yml`)
  - `workflow_run`: workflows `["Collect GitHub Analytics"]`, types `["completed"]` (only deploy when `github.event.workflow_run.conclusion == 'success'`)
  - `workflow_dispatch`
- **Permissions:** `contents: read`, `pages: write`, `id-token: write`.
- **Concurrency:** `group: pages`, `cancel-in-progress: false`.
- **Steps:**
  1. `actions/checkout@v4`
  2. Assemble a clean `_site/` directory containing only `index.html`, `.nojekyll`, and `data/stats.json` (if present). Do not expose `scripts/`, `tests/`, `worker/`, `config.json`, or `SPEC.md`.
  3. `actions/configure-pages@v5`
  4. `actions/upload-pages-artifact@v3` with `path: _site`
  5. `actions/deploy-pages@v4`

#### `.github/workflows/test.yml`
- **Name:** `Test`
- **Triggers:** `push` to `main`, `pull_request` to `main`.
- **Steps:**
  1. `actions/checkout@v4`
  2. `actions/setup-python@v5` (Python `3.12`)
  3. `pip install --quiet cryptography`
  4. `python -m py_compile scripts/collect.py scripts/mock_data.py`
  5. `python -m unittest discover -s tests -v`

### 7. `index.html`
Single-file responsive dashboard with inline SVG favicon (Catppuccin Mauve bar-chart icon).

**Theming (Catppuccin Mocha default + Latte toggle):**
- Define CSS custom properties on `:root` (Mocha) and `[data-theme="latte"]` (Latte):
  - **Mocha:** `--crust: #11111b`, `--mantle: #181825`, `--base: #1e1e2e`, `--surface0: #313244`, `--surface1: #45475a`, `--overlay0: #6c7086`, `--subtext0: #a6adc8`, `--subtext1: #bac2de`, `--text: #cdd6f4`, `--mauve: #cba6f7`, `--blue: #89b4fa`, `--teal: #94e2d5`, `--green: #a6e3a1`, `--yellow: #f9e2af`, `--peach: #fab387`, `--red: #f38ba8`.
  - **Latte:** `--crust: #dce0e8`, `--mantle: #e6e9ef`, `--base: #eff1f5`, `--surface0: #ccd0da`, `--surface1: #bcc0cc`, `--overlay0: #9ca0b0`, `--subtext0: #6c6f85`, `--subtext1: #5c5f77`, `--text: #4c4f69`, `--mauve: #8839ef`, `--blue: #1e66f5`, `--teal: #179299`, `--green: #40a02b`, `--yellow: #df8e1d`, `--peach: #fe640b`, `--red: #d20f39`.
- Persist theme selection in `localStorage` (`gh_stats_theme`) and re-render Chart.js instances with updated theme colors when toggled.

**Data Loading & Client-Side Decryption:**
- Fetch `./data/stats.json` with `{ cache: "no-store" }`.
- If missing or invalid, render a clean empty-state panel instructing the user to run the GitHub Action or `python scripts/mock_data.py`.
- If `"encrypted": true`:
  - Check `sessionStorage.getItem("gh_stats_passphrase")` first.
  - If missing or decryption fails, render a centered unlock card with password input, Unlock button, and inline error message (`--red`).
  - Decrypt via `crypto.subtle` (`PBKDF2` SHA-256 → `AES-GCM` 256-bit).
  - On success, save passphrase in `sessionStorage`, show a **Lock** button in the header, and render the dashboard.

**URL State Sync:**
- Read initial `repo` and `range` (`14`, `30`, `90`, `0`) from `URLSearchParams` on load.
- Update URL via `history.replaceState` whenever the selected repository or date range changes.

**Controls:**
- Repository dropdown (`All Repositories` + each individual repo).
- Date range button group: `14d`, `30d` (default active), `90d`, `All`.
- Theme toggle button (Mocha / Latte).
- **Lock** button (visible only when data is encrypted).

**KPI Cards (5–6) with Period-over-Period Deltas:**
1. **Stars** (`--yellow`) — delta vs. start of selected range.
2. **Forks** (`--blue`) — subtitle showing open issues, delta vs. start of range.
3. **Release Downloads** (`--peach`) — subtitle showing release count, delta vs. start of range.
4. **Views** (`--mauve`) — subtitle showing unique visitors, `%` delta vs. prior equal-length window.
5. **Clones** (`--green`) — subtitle showing unique cloners, `%` delta vs. prior equal-length window.
6. **Web Flashes** (`--teal`, shown when `data.flasher` is present) — total flashes in selected range (or all-time total in subtitle) with `%` delta vs. prior window. Filters automatically when a single repo is selected.

**Charts (Chart.js v4, side-by-side responsive grid):**
1. **Traffic:** Line chart with Views (`--mauve`, filled), Unique Views (`--blue`, dashed), Clones (`--green`, filled), Unique Clones (`--teal`, dashed).
2. **Growth:** Line chart with Stars (`--yellow`), Forks (`--blue`), and Downloads (`--peach`).
3. **Web Flashes (optional panel, shown when `data.flasher` is present):** Bar or line chart of daily flashes (`--teal`) for all repos or the currently selected repo.

**Tables:**
1. **Repositories Overview** (visible when `All Repositories` is selected):
   - Search/filter input above the table.
   - Clickable column headers to sort ascending/descending by Repository, Language, Stars, Forks, Downloads, Views (Range), Clones (Range), and Flashes (if `data.flasher` is present).
   - Clicking a repo name selects it in the dropdown and updates the URL.
2. **ESP32 Web Flasher Installs** (shown when `data.flasher` is present):
   - Lists each flashed repository, range flashes, and all-time flashes (sorted descending).
   - Clicking a row expands an inline sub-row showing the install breakdown by firmware version (`v0.1.39: 40`, etc.).
3. **Top Referrers:** Source, views, unique visitors (top 10, aggregated when viewing all repos).
4. **Popular Content / Paths:** Path (with title tooltip), views, unique visitors (top 10, aggregated when viewing all repos).
5. **Releases (Expandable):** Release tag (prefixed with repo name when viewing all), published date, total downloads (top 15, sorted newest first). Clicking a release row toggles an inline sub-row listing each asset's filename and download count.

### 8. Supporting Files
- **`Dockerfile`**: Minimal `nginx:alpine` image copying `index.html` and `data/` into `/usr/share/nginx/html/` for optional self-hosting.
- **`.dockerignore`**:
  ```gitignore
  .git/
  .github/
  .env
  .env.*
  .venv/
  __pycache__/
  _site/
  scripts/
  tests/
  worker/
  SPEC.md
  README.md
  ```
- **`.nojekyll`**: Empty file in repo root to bypass Jekyll processing.
- **`.gitignore`**:
  ```gitignore
  __pycache__/
  *.pyc
  .venv/
  .env
  .env.*
  .DS_Store
  _site/
  worker/node_modules/
  worker/.wrangler/
  worker/.dev.vars
  ```
- **`LICENSE`**: Standard MIT License.
- **`README.md`**:
  - GitHub Actions status badges for `collect.yml`, `pages.yml`, and `test.yml`.
  - Concise setup instructions:
    1. Configure `config.json` (manual vs. `auto_discover`).
    2. Create a Fine-Grained PAT (`Administration: Read-only`, `Metadata: Read-only`) and add `GHTRAFFIC_TOKEN` (plus optional `DASHBOARD_PASSPHRASE`) as repository secrets.
    3. Set **Settings → Pages → Source** to **GitHub Actions**.
    4. Run `Collect GitHub Analytics` manually (with optional `backfill_stars`).
    5. **Optional ESP32 Web Flasher Setup:**
       - `cd worker && npm install`
       - **Auth:** Run `npx wrangler login` (stores OAuth credentials in `~/.config/.wrangler/`, outside the repo—do not commit or store `CLOUDFLARE_API_TOKEN` in a `.env` file).
       - **Local testing:** Copy `worker/.dev.vars.example` to `worker/.dev.vars`, set a local `STATS_API_TOKEN`, and run `npm run dev`.
       - **Provision & deploy:**
         - `npx wrangler d1 create flash-stats` (copy `database_id` into `worker/wrangler.jsonc`)
         - `npx wrangler d1 execute flash-stats --remote --file=./schema.sql`
         - `npx wrangler secret put STATS_API_TOKEN`
         - `npx wrangler deploy`
       - Add `FLASHER_STATS_URL` and `FLASHER_STATS_TOKEN` (matching `STATS_API_TOKEN`) as GitHub Actions secrets in `gh-stats`.
       - Include the drop-in `navigator.sendBeacon` snippet for `nicholaswilde/esp32-web-flasher`:
         ```js
         function trackFlash(repo, version) {
           const payload = JSON.stringify({ repo, version });
           navigator.sendBeacon("https://flash-stats.nicholaswilde.io/event", payload);
         }
         ```
    6. Local dashboard testing with `python scripts/mock_data.py` + `python3 -m http.server`.

---

## Verification Checklist
Before finishing, verify:
- [ ] `python3 -m py_compile scripts/collect.py scripts/mock_data.py` passes with no syntax errors.
- [ ] `python3 -m unittest discover -s tests -v` passes all tests.
- [ ] `python3 scripts/mock_data.py` generates a valid `data/stats.json` (including `flasher` data).
- [ ] `config.json` and `worker/package.json` are valid JSON, and all workflows under `.github/workflows/` are valid YAML.
- [ ] `worker/src/index.js` has no syntax errors (`node --check worker/src/index.js` if Node is available).
- [ ] `.gitignore` and `.dockerignore` exclude `.env`, `.env.*`, and `worker/.dev.vars`.
- [ ] All files use 2-space indentation.
- [ ] `index.html` handles missing, plaintext, encrypted, and with/without `flasher` `data/stats.json` cleanly without uncaught console errors.

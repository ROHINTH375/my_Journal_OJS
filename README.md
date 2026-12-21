# OJS Docker deployment (local dev)

Docker Compose setup to run [Open Journal Systems](https://pkp.sfu.ca/ojs/) locally, based on
PKP's official [pkp/containers](https://github.com/pkp/containers) tooling.

Used alongside [my_Journal_FE](https://github.com/ROHINTH375/my_Journal_FE) and
[my_Journal_BE](https://github.com/ROHINTH375/my_Journal_BE).

## Setup

1. Copy the env template and fill in real values:
   ```
   cp .env.example .env
   ```
   At minimum, replace `DB_PASS` with a real password.

2. Download the OJS config template matching your `PKP_VERSION`/`PKP_TOOL` into
   `volumes/config/pkp.config.inc.php` (gitignored — this file ends up holding your DB
   credentials once installed, so it's never committed):
   ```
   curl -sL "https://github.com/pkp/ojs/raw/<version-tag>/config.TEMPLATE.inc.php" \
     -o volumes/config/pkp.config.inc.php
   ```
   Find the exact tag your `lts`/`PKP_VERSION` image resolves to by checking
   `/var/www/html/dbscripts/xml/version.xml` inside the running `app` container after first boot.

3. Bring the stack up:
   ```
   docker compose up -d
   ```

## Installing OJS

**Use the CLI installer, not the web installer.** On Docker Desktop for Windows, the browser-driven
web installer (`/index.php/index/en/install`) can silently die partway through — the install
genuinely takes several minutes (schema + locale data), and Docker Desktop's Windows port-forwarding
layer kills long idle HTTP connections around ~90s. PHP aborts execution the moment the connection
drops (no error logged), leaving the DB half-populated.

The CLI installer bypasses HTTP entirely:

```
docker exec -i <app-container-name> php /var/www/html/tools/install.php < install-answers.txt
```

`install-answers.txt` needs one line per prompt, **in this exact order** (each `readParam` with no
default value will hang waiting for non-empty input if you get the order wrong):

```
en
                              <- additionalLocales (blank = none), separate prompt from locale
/var/www/files
<admin-username>
<admin-password>
<admin-password-again>
<admin-email>
mysqli
db
pkp
<db-password>
pkp
<oai-repository-id>
n                             <- enableBeacon
y                             <- confirm install
```

On success it prints `Successfully installed version X.Y.Z.N`.

### Known post-install gotcha: `allowed_hosts`

The installer sometimes writes `allowed_hosts = "[\"\"]"` into `config.inc.php` instead of leaving
it as the trusted-all-hosts default. This blocks every request with `400 Server host not allowed`.
Fix by editing `volumes/config/pkp.config.inc.php`:

```ini
allowed_hosts = '["localhost", "localhost:8080", "127.0.0.1", "127.0.0.1:8080"]'
```

then `docker compose restart app`.

## Why named volumes for `private_files`/`public_files`

`docker-compose.yml` uses Docker named volumes (not host bind-mounts) for the database and
uploaded-files directories. Bind-mounting those paths from a Windows host through Docker Desktop can
report incorrect writability to PHP's `is_writable()`/`mkdir()` — the install's file-directory check
fails even though a manual `docker exec ... touch` succeeds — and separately can corrupt MariaDB's
InnoDB files on abrupt container restarts. Named volumes live in Docker's own Linux-backed storage
and avoid both problems.

## Connecting to `my_Journal_BE` and `my_Journal_FE`

Once OJS is installed and your journal is created (default journal path: `lattice`):

1. **Generate an API Key in OJS**:
   - Sign in as an OJS administrator/editor → **Users & Roles** (or your user profile) → **API Key** → generate a secret and copy the token.
   - Ensure `api_key_secret` is set to a non-empty random string in `volumes/config/pkp.config.inc.php`.
2. **Wire `my_Journal_BE`**:
   - Set `OJS_URL=http://localhost:8080`, `OJS_JOURNAL_PATH=<your-journal-path>`, and `OJS_API_KEY=<token>` in `my_Journal_BE/.env`.
   - Set `OJS_SYNC_SUBMISSIONS=true` if you also want submissions made via `my_Journal_FE` (`/submit`) forwarded into OJS automatically.
3. **Sync Issues & Articles**:
   - In `my_Journal_FE` (`/admin`), click **Sync from OJS** (or call `POST /api/admin/ojs/sync`) to pull published issues, articles, and PDF galleys from OJS into MongoDB.
   - Or trigger automated syncs via `POST /api/ojs/webhook` (`x-ojs-webhook-secret` header) or `OJS_SYNC_INTERVAL_MS`.


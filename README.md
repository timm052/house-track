# House Track

A self-hosted app for a household buying a house: every candidate property, each person's opinions, campaign and price history, and relists. It's built for Victoria, Australia (addresses, stamp duty, school zones and planning overlays), runs on your own server with Docker, and is reached privately over [Tailscale](https://tailscale.com).

## What it does

- **Houses (phone):** every candidate as a card, with quick filters (this week, sale method, your verdict, hide your excluded, suburb), sorting, and the same saved views as Overview.
- **Overview (desktop):** an Excel-like grid of every house and every field. Edit in place, paste ranges, fill down, undo, filter and sort each column, save shared views, export CSV. If two people edit the same field at once, the second save is stopped and you choose whose value to keep.
- **Per-person verdicts** before and after inspecting, with history, and a **"We disagree"** list of houses where your verdicts differ.
- **Campaigns and money:** price guides over time (with a chart), joint reserve estimate, expected sale and walk-away limit, agents, outcomes and relists, comparable sales, a due-diligence checklist, and all-in costs including Victorian stamp duty and the most you can afford to bid.
- **Auction day:** your limit shown large, one-tap bid increments, a bid log, and a hard stop before recording a bid of ours over the limit.
- **Map:** every house on a basemap, areas each person draws (yours grey houses out for you only; your partner sees a "flagged by" badge), and school zones and planning overlays (flood, bushfire, heritage, vegetation, residential zones) as layers.
- **Pins and travel:** address autocomplete and automatic pins from G-NAF, with free OpenStreetMap search as a fallback and a manual pin always available. Walking time to your chosen stations, the hills on the way, and walking, driving and public transport times to places like work (favourite up to five).
- **Driveway mode (phone):** GPS finds the house you're standing at; three big buttons record a verdict with a dictated note; the camera uploads photos. With no signal, verdicts and notes wait on the phone and send when you're back online.
- **Inspections and calendar:** inspection times with each person's notes, and a calendar feed your phone subscribes to (inspections, auctions, EOI closings, with a reminder).
- **Scores:** each of you scores houses 1–5 against your own weighted criteria; see totals, compare 2–4 houses side by side.
- **Listing import:** paste a listing link, or use the bookmarklet from Settings, and the Add form fills itself in for you to check. ⚠ This reads the listing sites' pages, so it can break whenever they change.
- **Photos, documents and floor plans:** photos (thumbnails, dates from the camera), documents such as the Section 32 and building report, and floor plans you can measure and furnish.
- **Blocks:** every land parcel in chosen suburbs with its size, frontage, slope and orientation, on the map.

## Stack

| Part | What |
|---|---|
| `api/` | Python 3.11+, FastAPI and psycopg 3 with hand-written SQL. Also runs a background worker for geocoding and routing. |
| Database | PostgreSQL 18 with PostGIS 3.6. Migrations are plain SQL in `api/migrations/`, applied automatically when the API starts. |
| `web/` | React 19 and Vite, installable as a phone app, with MapLibre for the map and RevoGrid for the Overview grid. Served by Caddy. |
| Access | A Tailscale sidecar gives the app HTTPS at `https://<TS_HOSTNAME>.<your-tailnet>.ts.net`. Nothing is exposed to the internet or the LAN. |

[docs/DESIGN.md](docs/DESIGN.md) explains the design decisions and the domain model. [CHANGELOG.md](CHANGELOG.md) lists what changed in each release.

## Install

There are two ways to run it:

- **From published images**, with no copy of the source on the server, and nightly self-updates. Written for Unraid, but works on any Docker host: see [deploy/INSTALL.md](deploy/INSTALL.md).
- **From this repository**, building the images yourself, as below.

### Prerequisites

- A Linux server (or any machine) with Docker and Docker Compose v2, on amd64.
- About 4 GB of disk for the data after setup, on a fast disk (an SSD; PostgreSQL is slow on Unraid's `/mnt/user`).
- A free Tailscale account, with the devices you'll use the app from signed in to it.

### 1. Tailscale

In the [Tailscale admin console](https://login.tailscale.com/admin):

1. On the **DNS** page, turn on **MagicDNS** and **HTTPS certificates**.
2. Under **Settings → Keys**, generate a **reusable** auth key.

### 2. Configure

```bash
git clone https://github.com/timm052/house-track.git
```

```bash
cd house-track && cp .env.example .env
```

Edit `.env`. The settings:

| Setting | Required | What |
|---|---|---|
| `DATA_DIR` | yes | Where the database, photos, tiles and Tailscale state live, on the Docker host. |
| `BACKUP_DIR` | yes | Where backups go; ideally a different disk from `DATA_DIR`. |
| `DB_PASSWORD` | yes | A long random password. Only used inside the stack. |
| `TS_AUTHKEY` | yes | The reusable Tailscale auth key from step 1. |
| `TS_HOSTNAME` | no | The app's name on your tailnet (default `house`). |
| `TZ` | no | Time zone (default `Australia/Melbourne`). |
| `REGION` | no | Region pack (default `vic`; Victoria is the only one). |
| `BBOX` | no | `minLon,minLat,maxLon,maxLat` to limit the optional local basemap and routing to an area. Empty means the whole region. |
| `ARCGIS_API_KEY` | no | A free ArcGIS key for Esri satellite photos on the map (see `.env.example`). |
| `OFFSITE_TARGET` | no | An rclone remote for the offsite backup copy (see Backups). |
| `VALHALLA_URL` | no | Routing engine. Defaults to the free public FOSSGIS server. |
| `NOMINATIM_URL` | no | Geocoding fallback. Defaults to public Nominatim; set it empty to turn it off. |
| `IMAGE_OWNER`, `VERSION` | no | Only when running published images instead of building (see deploy/INSTALL.md). |

`.env` holds your secrets and is ignored by git. Never commit it.

### 3. Start

```bash
docker compose up -d --build
```

The first build takes several minutes. The API creates the database tables as it starts.

### 4. Load the region data

This loads G-NAF addresses for all of Victoria (a 1.9 GB download, about 15 minutes), the station list from OpenStreetMap, and the school zones:

```bash
docker compose --profile setup run --rm setup
```

Re-run it about once a quarter to pick up new addresses. Steps can be run on their own, for example `docker compose --profile setup run --rm setup gnaf`.

Everything else streams from free public services as you use the app: the basemap (OpenFreeMap), planning overlays (Vicmap; each house's overlays are looked up once and saved), walking and driving times (the FOSSGIS Valhalla server, one request per second), and public transport journeys (Transitous, one request every two seconds, each journey kept for a fortnight).

**Optional, for offline use:** `docker compose --profile setup run --rm setup tiles osm` downloads a basemap extract and the OpenStreetMap road network (about 1 GB more, plus 2 GB of RAM to route). Then start local routing with `docker compose --profile local-routing up -d` and set `VALHALLA_URL=http://valhalla:8002` in `.env`. The local basemap is only used if it covers all of Victoria, or when the device is offline.

### 5. Open it

On any device signed in to your tailnet, open `https://<TS_HOSTNAME>.<your-tailnet>.ts.net` (your tailnet's name is on the admin console's DNS page). The first visit can take a minute while Tailscale issues the certificate. Name the household's members, then go to **Settings → Choose stations and places**.

On a phone, add the app to the home screen to install it. Offline mode and GPS need the HTTPS address.

### Updating

```bash
git pull && docker compose up -d --build
```

Database migrations run automatically when the API starts. If the database already has data, a `pre-migrate-*.dump` is written to `BACKUP_DIR/db` first. See [CHANGELOG.md](CHANGELOG.md) for what changed.

## Backups

Run nightly (on Unraid, with the User Scripts plugin; elsewhere, with cron):

```bash
docker compose --profile ops run --rm backup && docker compose --profile ops run --rm offsite
```

`backup` writes a timestamped `pg_dump` to `BACKUP_DIR/db` (kept for 60 days) and mirrors photos and documents to `BACKUP_DIR/blobs`. `offsite` copies the backup folder to `OFFSITE_TARGET` with rclone over the tailnet; configure the rclone remote in `DATA_DIR/rclone/rclone.conf`, or leave out the `offsite` step. The address data, tiles and routing data aren't backed up, because setup rebuilds them.

To restore (stops the API, replaces the database, restarts), using a dump file name from `BACKUP_DIR/db`:

```bash
docker compose stop api && docker compose --profile ops run --rm restore house-20260922T020000.dump && docker compose start api
```

## Unraid

Put `DATA_DIR` on a cache-pool path such as `/mnt/cache/appdata/housetrack`; PostgreSQL is slow through `/mnt/user`. Put `BACKUP_DIR` on an array share. Run the stack with the Compose Manager plugin. The stack brings its own Tailscale sidecar, so Unraid's built-in Tailscale integration isn't needed. [deploy/INSTALL.md](deploy/INSTALL.md) walks through it step by step.

## Develop

You need Docker, [uv](https://docs.astral.sh/uv/) for the API and Node.js 24 for the web app.

### Local stack

Runs everything without Tailscale on `http://localhost:8080`, using `.env.dev` (development settings only, no real secrets):

```bash
docker compose -p housetrack-dev -f compose.yaml -f compose.dev.yaml --env-file .env.dev up -d --build
```

Offline mode and GPS need HTTPS, so test those on a real deployment. The dev stack doesn't call public Nominatim.

To try the map, routing and station list without the multi-gigabyte downloads, load a synthetic street grid near Box Hill (in Git Bash on Windows, prefix the docker commands with `MSYS_NO_PATHCONV=1`):

```bash
cd api && uv run python -m tests.osm_fixture ../.dev-data/downloads/fixture.osm && cd ..
```

```bash
docker compose -p housetrack-dev -f compose.yaml -f compose.dev.yaml --env-file .env.dev --profile setup run --rm --entrypoint osmium setup cat --overwrite -o /downloads/fixture.osm.pbf /downloads/fixture.osm
```

```bash
docker compose -p housetrack-dev -f compose.yaml -f compose.dev.yaml --env-file .env.dev --profile setup run --rm -e OSM_EXTRACT_URL=file:///downloads/fixture.osm.pbf -e BBOX=145.10,-37.84,145.14,-37.80 setup osm tiles
```

### Tests

API tests run against a scratch PostGIS server:

```bash
docker run -d --name housetrack-testdb -e POSTGRES_USER=house -e POSTGRES_PASSWORD=house -p 55432:5432 postgis/postgis:18-3.6
```

```bash
cd api && TEST_ADMIN_URL=postgresql://house:house@localhost:55432/postgres uv run pytest
```

Browser tests (Playwright) are in `web/e2e/`.

### Frontend on its own

`cd web && npm install && npm run dev` serves the app with hot reload and proxies `/api` to `localhost:8000`. Run the API alongside it with `cd api && uv run uvicorn app.main:app --reload`, with `DATABASE_URL` pointing at a database.

### Layout

| Path | What |
|---|---|
| `api/migrations/` | Forward-only SQL migrations. `0001_schema_v1.sql` is the original domain model. |
| `api/app/` | FastAPI app: `migrate.py` (runner + pre-migration dump), `address.py` (normaliser, the fallback property key), `gnaf.py` (address lookups), `worker.py` (background geocoding and routing), `routes/`. |
| `api/app/setup/` | Region data setup: G-NAF loader, OSM clip and station list, basemap extract, school zones and planning overlays; `regions.py` is the region pack list. |
| `api/tests/` | Unit tests, plus integration tests that exercise the schema's own rules. |
| `web/src/` | React app (installable phone app): houses, Overview grid, map, driveway, auction, calendar, compare; `outbox.ts` is the offline queue. |
| `web/e2e/` | Playwright browser tests. |
| `compose.yaml` | Production stack; `compose.dev.yaml` overrides it for local use. |
| `deploy/` | Installing and updating from published images (`INSTALL.md`, `update.sh`), and the Tailscale HTTPS config (`serve.json`). |
| `.github/workflows/images.yml` | On a `v*` tag: runs the tests, then publishes the images to GitHub's container registry. |
| `docs/DESIGN.md` | Design decisions, domain model and architecture. |

### Publishing images

Push a version tag (`git tag v0.4.26 && git push --tags`). The workflow runs the tests and publishes `ghcr.io/<owner>/housetrack-{api,setup,web}` for amd64. Make the packages public in GitHub's package settings if others should be able to pull them without a token. Add the release's notes to [CHANGELOG.md](CHANGELOG.md).

## Data sources

G-NAF © Geoscape Australia (Open G-NAF EULA). Map data © OpenStreetMap contributors (ODbL); basemap tiles by OpenFreeMap (or Protomaps when installed locally); stations via the Overpass API; routing by Valhalla on the FOSSGIS server. Public transport journeys by Transitous (transitous.org), from PTV and V/Line timetables. School zones © State of Victoria (Department of Education), and Vicmap Planning © State of Victoria, both via DataVic (CC BY 4.0). Geocoding fallback by Nominatim/OpenStreetMap (usage policy: at most one request per second, which the worker respects).

## Licence

MIT. See [LICENSE](LICENSE).

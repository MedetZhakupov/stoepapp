# Stoep backend

Kotlin + Ktor API behind the app. It turns a listing link or typed address into BAG address candidates and builds
the report for one address from Dutch open data. It returns codes and numbers only; the app writes every sentence.
It never requests a listing page: links are parsed from the URL path alone.

## Run

```bash
cp .env.example .env              # optional: keys switch on energy labels and nearby places
docker compose up -d --wait       # PostgreSQL 16 + PostGIS (optional: without it reports are cached in memory)
./gradlew run                     # http://localhost:8080
./gradlew test                    # recorded fixtures only, no network (TEST_DATABASE_URL=postgresql://… also runs the PostGIS tests)
./gradlew importLayers            # load the Leefbaarometer buurt scores into PostGIS (needs DATABASE_URL)
./gradlew importSchools           # load DUO school locations into PostGIS, placed through PDOK (needs DATABASE_URL, a few minutes)
./gradlew importTilesets          # publish the liveability tileset to Mapbox (needs MAPBOX_SECRET_TOKEN, MAPBOX_USERNAME)
```

Needs JDK 17+. Point the app at it with `STOEP_API_BASE_URL = http:/$()/localhost:8080` in `Config/Secrets.xcconfig`.
Without a Stoep Pass the report has no `pass` part, so to see pass sections locally send a signed transaction
(see Stoep Pass below) or use the app's StoreKit configuration against a deployed backend.

## Endpoints

| Method | Path | Input | Returns |
| --- | --- | --- | --- |
| GET | `/v1/resolve` | `url` (shared link) or `q` (typed text) | `{ "candidates": [...] }`, up to 5 |
| GET | `/v1/suggest` | `q` (partial address) | `{ "candidates": [...] }` |
| GET | `/v1/report/{bagId}` | BAG verblijfsobject ID, optional `sourceUrl`; optional `X-Stoep-Pass` header | Report JSON (`Stoep/Models/Report.swift`), cached 7 days. `pass` is left out without a verified pass |
| GET | `/health` | | `{ "status": "ok" }` |

Unknown or malformed BAG IDs return 404. An upstream outage during resolve/suggest returns 502.

## Sources per section

| Section | Source | Key |
| --- | --- | --- |
| address, candidates | PDOK Locatieserver | none |
| free.building (year, area, use, units) | PDOK BAG OGC API v2 (`verblijfsobject`, `pand`) | none |
| free.building.monument | RCE rijksmonument points (PDOK WFS `ps-ch`), point inside the pand footprint | none |
| pass.neighbourhood | CBS Kerncijfers wijken en buurten 2025/2024/2023 (OData), newest non-empty value per field | none |
| pass.value (indicative range) | CBS Kerncijfers buurt average WOZ value x CBS price index of existing homes (85773NED, OData); not per home, see `docs/decisions.md` | none |
| free.expat.vveLikely | BAG: more than one unit in the pand | none |
| free.energy | EP-Online API v5 | `EP_ONLINE_API_KEY` |
| free.liveability | Leefbaarometer 3.0, measurement 2020 (BZK, CC0): buurt shapes and scores, municipality score as `cityAvg`. Matched by location in PostGIS, loaded by `importLayers`. Left out without a database | `DATABASE_URL` |
| pass.risks.noiseDb | RIVM Atlas Leefomgeving, Lden road traffic 2020: WMS GetFeatureInfo on the layer the app draws (Public Domain Mark) | none |
| pass.risks.floodDepthM | Rijkswaterstaat ROR3 maximum water depth, 1-in-1,000-years scenario: WFS point query, class midpoint in metres (Public Domain Mark). `null` outside every flood cell | none |
| pass.schools, free.teasers.schoolsWithin1km | DUO Open Onderwijsdata `adressen_bo`, `adressen_vo`, `adressen_so` (CC BY 4.0): every funded primary, secondary and special school location. DUO publishes no coordinates, so `importSchools` places each postcode and house number through the PDOK Locatieserver (BAG). Primary and special within 1.5 km, secondary within 3 km, at most 6 per group, nearest first. Left out without a database. No inspection verdicts (below) | `DATABASE_URL` |
| pass.safety, free.teasers.safetyAvailable | Police open data "Geregistreerde misdrijven; soort misdrijf, wijk, buurt, jaarcijfers" (`47018NED` on the police's CBS StatLine API, CC BY 4.0) over residents from CBS Kerncijfers (above): crimes per 1,000 residents in the newest published year against the municipality, a trend (±10%) and the top 3 kinds. Road accidents are not counted. A buurt under 200 residents uses its wijk (`level: wijk`) | none |
| free.nearby | Per kind: Mapbox Tilequery `transit_stop_label` (metro, tram, bus within 1 km); Mapbox Search Box category search (train station 3 km, supermarket 1 km, park 1.5 km). `free.nearbySearched` lists every kind and radius, so "none within" can be shown | `MAPBOX_SERVER_TOKEN` |

The report is split into `free` and `pass` (SPEC v2 §11). Phase 2 is live: `pass` is only returned with a verified
`X-Stoep-Pass` header (below); otherwise it is left out (`pass: null`). `sources` still lists every section, so the
app knows where to draw a lock.

A risks section is unavailable only when both flood and noise fail; if one fails the other number is returned and the
report is not cached.

A section whose key is empty is `null` without calling its API. A section whose source fails is `null`, gets a
`sources` entry with `"status": "unavailable"`, and the report is not cached, so the next request tries again.
`sources` lists name and `asOf` for each section present. See `docs/decisions.md`.

Not built yet: `schools[].inspection` (the Inspectie's open verdicts entries in the data.overheid.nl catalogue list no files and were last changed in 2020–2022), `internationalSchools` (no open dataset; see `docs/decisions.md`), `works`, per-home WOZ (`free.valueLatest`, `value.woz`: the waardeloket forbids automated retrieval),
`risks.heatStress` and `risks.foundationRisk` (no open national source with a clear licence; the Klimaateffectatlas
is not used, see `docs/decisions.md`), `expat.erfpacht` (the Amsterdam data API has no erfpacht dataset with a stated licence; `brk2` has none, so it is left off, see `docs/decisions.md`). `BAG_API_KEY` is read but unused: the keyless OGC API covers the building facts.

## Stoep Pass (`X-Stoep-Pass`)

The app sends the StoreKit 2 signed transactions (`VerificationResult.jwsRepresentation`) behind its current pass,
comma separated, oldest first: the run of back-to-back passes that ends in today's expiry, newest 3 at most (each is
about 4.5 KB; the server accepts up to 4 and a 32 KB header block). The server, in `pass/PassVerifier.kt`:

1. checks the ES256 signature against the `x5c` chain in the JWS header (leaf, intermediate, root), that the chain's
   root is the bundled **Apple Root CA - G3** (`src/main/resources/apple/AppleRootCA-G3.cer`, a public certificate;
   SHA-256 `63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79`),
   that the leaf and intermediate carry Apple's App Store marker extensions, and that the chain was valid on the
   transaction's `signedDate`;
2. accepts only `bundleId` = `STOEP_BUNDLE_ID`, an environment in `STOEP_PASS_ENVIRONMENTS`, no `revocationDate`,
   and `productId` `nl.stoep.pass.3m` (90 days) or `nl.stoep.pass.6m` (180 days);
3. folds the purchases in date order like `PassStore.expiry`: `expiry = max(expiry, purchaseDate) + days`.

An unexpired result means a pass. A bad, missing or expired header is not an error, just no pass. The cache holds
the full report; `pass` is removed per request, and the response carries `Vary: X-Stoep-Pass` and
`Cache-Control: private`, so nothing is shared between users or by a proxy.

Limits: no Apple key is needed (the JWS carries its own chain), but the server never asks Apple, so a refunded
transaction keeps unlocking until its copy leaves the app (the app drops revoked ones) and a leaked JWS can be
replayed by someone else. Closing both needs the App Store Server API (an In-App Purchase key from App Store Connect
and server notifications); not built. Xcode's local StoreKit transactions are not signed by Apple and never verify,
so a debug build against the deployed backend shows locked sections.

## Deploy

The API is a container (`Dockerfile`) that needs PostgreSQL with PostGIS. `render.yaml` is a [Render](https://render.com)
Blueprint for it: a Docker web service and a managed PostgreSQL database with PostGIS, both in Frankfurt (data and users
are Dutch), health check on `/health`, deploys on every commit to the connected branch. Nothing in it is a secret.

Steps (needs a Render account; nothing here has been deployed yet):

1. Push the repo to GitHub. In Render: **New > Blueprint**, pick the repo, set the Blueprint path to `backend/render.yaml`.
2. Render asks for the `sync: false` secrets. Fill in `EP_ONLINE_API_KEY` and `MAPBOX_SERVER_TOKEN` (either can stay
   empty: that section is then off). `DATABASE_URL` is wired to the database automatically.
3. After the first deploy, `curl https://<service>.onrender.com/health` returns `{"status":"ok"}` and
   `/v1/suggest?q=keizersgracht 130` returns candidates. The schema (including `CREATE EXTENSION postgis`) is applied at
   startup.
4. Release builds: in `Config/Secrets.xcconfig` add
   `STOEP_API_BASE_URL[config=Release] = https:/$()/<service>.onrender.com` (or your custom domain, no trailing slash),
   then archive. Leaving it empty keeps the bundled sample data. A custom domain such as `api.stoep.app` is set in
   Render under Settings > Custom Domains plus a CNAME.

Environment variables (see `.env.example`; never commit values):

| Variable | Secret | Needed |
| --- | --- | --- |
| `DATABASE_URL` | yes | Set by the Blueprint. Empty or unreachable: reports are cached in memory per instance |
| `EP_ONLINE_API_KEY` | yes | Energy labels. Empty = section off |
| `MAPBOX_SERVER_TOKEN` | yes | Nearby places. Empty = section off |
| `BAG_API_KEY` | yes | Unused |
| `MAPBOX_SECRET_TOKEN` | yes | Import job only; do not set on the API service |
| `MAPBOX_USERNAME` | no | Import job only: the account that owns the published tilesets |
| `STOEP_BUNDLE_ID` | no | Default `com.medetzhakupov.stoep` |
| `STOEP_PASS_ENVIRONMENTS` | no | Default `Production,Sandbox` |
| `PORT` | no | Set by the host; default 8080 |

Any container host with PostGIS works the same way (`docker build backend`, set the variables, health check `/health`).
Build the image locally with `docker build -t stoep-api backend`.

## Data imports (run once after the first deploy)

A fresh database has no liveability scores and no schools, so those report sections stay empty until the imports have
run. The workflow `.github/workflows/backend-imports.yml` runs them against the deployed database from GitHub, so nothing
needs to run on your machine. Flood and noise (`risks`) and safety are live queries: there is nothing to import for them.

**1. Add the secrets** in the repo under **Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Value | Used by |
| --- | --- | --- |
| `DATABASE_URL` | The database's **External** connection string (below) | all three jobs |
| `MAPBOX_SECRET_TOKEN` | Mapbox secret token (`sk.…`) with the `tilesets:read`, `tilesets:write` and `tilesets:list` scopes. If you named it `MAPBOX_SERVER_TOKEN`, that is accepted too, but it must start with `sk.`: the public `pk.` token the API uses for nearby places cannot publish | tilesets |
| `MAPBOX_USERNAME` | Your Mapbox account name: the part before the dot in `owner.stoep-liveability` | tilesets |

Nothing else is needed: the imports use no other key (PDOK and DUO are keyless). Do not put these in `render.yaml` or in a
file in the repo.

**Where to find the connection string:** Render dashboard → the Stoep PostgreSQL database → **Connect** (or **Info**) →
**External Database URL**, starting `postgresql://` and ending in `.frankfurt-postgres.render.com/<db>`. Use the external one:
the *Internal* URL only resolves inside Render, so a GitHub runner cannot reach it. If the database has an IP allow list
(Networking → Inbound), it must allow GitHub's runners (the default, all addresses, does).

**2. Run it:** **Actions → Backend data imports → Run workflow**, keep `all`, Run. Three jobs start:

1. **Liveability** (`importLayers`, a few minutes) and **Schools** (`importSchools`, about 4 minutes) run in parallel.
2. **Mapbox liveability tileset** (`importTilesets`) runs after Liveability, because it publishes those scores. It still
   runs if Liveability failed (it then publishes the previous load).

Each job is independent: one failing does not stop the others, and you can re-run just the failed job from the run page, or
pick `layers`, `schools` or `tilesets` in the Run workflow form. The first import needs the API to have been deployed once (it creates
the tables at startup; the import creates them too if missing). A job with a missing secret fails at once with a message
naming it, without printing any value.

**3. Check the data landed.** The report is cached for 7 days, so a report built before the import keeps its old
shape until it expires; pick an address you have not requested yet, or check the counts directly:

```bash
# Liveability and the school and safety teasers are free (no Stoep Pass needed); `sources` shows which sections were built.
curl -s https://stoep-api.onrender.com/v1/report/0363010001025352 |
  jq '{liveability: .free.liveability, teasers: .free.teasers, sources: [.sources[] | select(.section | IN("liveability","schools","risks","safety")) | {section, status}]}'
```

Expect `liveability` to be an object with a score (not `null`), `teasers.schoolsWithin1km` to be a number (0 is possible, `null`
means the schools import has not run), `teasers.safetyAvailable` `true`, and `sources` to list `liveability`, `schools`, `risks`
and `safety` without `"status": "unavailable"`. The risks numbers (`pass.risks`) and the full school and safety lists need a
Stoep Pass, so only their `sources` entries show here; `teasers.risksMediumOrHigh` is not filled yet. `liveability: null` or no school entry means the import has not finished or the API cannot reach the
database; the first request after a Render sleep can also take about a minute. If you do not have `jq`, drop the last line and read the JSON.

**Monthly refresh (off by default):** DUO and the Leefbaarometer change rarely. To run all three on the 1st of each month at
04:00 UTC, add the repository **variable** (not a secret) `STOEP_MONTHLY_IMPORTS` = `true` under Settings → Secrets and
variables → Actions → Variables. Delete it to switch the schedule off. GitHub runs schedules from the default branch only.

## Layout

| Path | What |
| --- | --- |
| `src/main/kotlin/app/stoep/Application.kt` | Server, routes, wiring |
| `src/main/kotlin/app/stoep/sources` | One client per upstream source |
| `src/main/kotlin/app/stoep/resolve` | Listing URL parser (port of `Shared/ListingURLParser.swift`) and candidate matching |
| `src/main/kotlin/app/stoep/report` | Report model and assembly |
| `src/main/kotlin/app/stoep/imports` | Import job: Leefbaarometer and DUO school loads into PostGIS, Mapbox tileset publishing |
| `src/main/kotlin/app/stoep/pass` | `X-Stoep-Pass` verification (StoreKit 2 JWS, Apple root chain, expiry) |
| `src/main/kotlin/app/stoep/cache` | `report` table cache (PostgreSQL) with an in-memory fallback |
| `src/main/resources/db/schema.sql` | Schema, applied at startup |
| `src/test/resources/fixtures` | Recorded upstream responses (see its README) |

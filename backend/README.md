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
./gradlew importTilesets          # publish the liveability tileset to Mapbox (needs MAPBOX_SECRET_TOKEN, MAPBOX_USERNAME)
```

Needs JDK 17+. Point the app at it with `STOEP_API_BASE_URL = http:/$()/localhost:8080` in `Config/Secrets.xcconfig`.

## Endpoints

| Method | Path | Input | Returns |
| --- | --- | --- | --- |
| GET | `/v1/resolve` | `url` (shared link) or `q` (typed text) | `{ "candidates": [...] }`, up to 5 |
| GET | `/v1/suggest` | `q` (partial address) | `{ "candidates": [...] }` |
| GET | `/v1/report/{bagId}` | BAG verblijfsobject ID, optional `sourceUrl` | Report JSON (`Stoep/Models/Report.swift`), cached 7 days |
| GET | `/health` | | `{ "status": "ok" }` |

Unknown or malformed BAG IDs return 404. An upstream outage during resolve/suggest returns 502.

## Sources per section

| Section | Source | Key |
| --- | --- | --- |
| address, candidates | PDOK Locatieserver | none |
| free.building (year, area, use, units) | PDOK BAG OGC API v2 (`verblijfsobject`, `pand`) | none |
| free.building.monument | RCE rijksmonument points (PDOK WFS `ps-ch`), point inside the pand footprint | none |
| pass.neighbourhood | CBS Kerncijfers wijken en buurten 2025/2024/2023 (OData), newest non-empty value per field | none |
| free.expat.vveLikely | BAG: more than one unit in the pand | none |
| free.energy | EP-Online API v5 | `EP_ONLINE_API_KEY` |
| free.liveability | Leefbaarometer 3.0, measurement 2020 (BZK, CC0): buurt shapes and scores, municipality score as `cityAvg`. Matched by location in PostGIS, loaded by `importLayers`. Left out without a database | `DATABASE_URL` |
| pass.risks.noiseDb | RIVM Atlas Leefomgeving, Lden road traffic 2020: WMS GetFeatureInfo on the layer the app draws (Public Domain Mark) | none |
| pass.risks.floodDepthM | Rijkswaterstaat ROR3 maximum water depth, 1-in-1,000-years scenario: WFS point query, class midpoint in metres (Public Domain Mark). `null` outside every flood cell | none |
| free.nearby | Per kind: Mapbox Tilequery `transit_stop_label` (metro, tram, bus within 1 km); Mapbox Search Box category search (train station 3 km, supermarket 1 km, park 1.5 km). `free.nearbySearched` lists every kind and radius, so "none within" can be shown | `MAPBOX_SERVER_TOKEN` |

The report is split into `free` and `pass` (SPEC v2 §11). In phase 1 `pass` is always returned and the app gates
what it shows; phase 2 will return `pass: null` without a verified `X-Stoep-Pass` header.

A risks section is unavailable only when both flood and noise fail; if one fails the other number is returned and the
report is not cached.

A section whose key is empty is `null` without calling its API. A section whose source fails is `null`, gets a
`sources` entry with `"status": "unavailable"`, and the report is not cached, so the next request tries again.
`sources` lists name and `asOf` for each section present. See `docs/decisions.md`.

Not built yet: `value` (WOZ has no official API; fallback is CBS price per m²), `risks.heatStress` and
`risks.foundationRisk` (no open national source with a clear licence; the Klimaateffectatlas is not used, see
`docs/decisions.md`), `expat.erfpacht` (Amsterdam data API). `BAG_API_KEY` is read but unused: the keyless OGC API covers the building facts.

## Layout

| Path | What |
| --- | --- |
| `src/main/kotlin/app/stoep/Application.kt` | Server, routes, wiring |
| `src/main/kotlin/app/stoep/sources` | One client per upstream source |
| `src/main/kotlin/app/stoep/resolve` | Listing URL parser (port of `Shared/ListingURLParser.swift`) and candidate matching |
| `src/main/kotlin/app/stoep/report` | Report model and assembly |
| `src/main/kotlin/app/stoep/imports` | Import job: Leefbaarometer load into PostGIS, Mapbox tileset publishing |
| `src/main/kotlin/app/stoep/cache` | `report` table cache (PostgreSQL) with an in-memory fallback |
| `src/main/resources/db/schema.sql` | Schema, applied at startup |
| `src/test/resources/fixtures` | Recorded upstream responses (see its README) |

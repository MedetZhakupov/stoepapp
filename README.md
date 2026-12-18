# Stoep (iOS)

Share a Dutch listing link (or type an address) and get a property report with a 3D map, built on open data only. See the POC spec for scope.

## Setup

```bash
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # add your Mapbox public token (pk.…)
xcodegen generate
open Stoep.xcodeproj
```

- **Xcode 26+, iOS 26+.** The `.xcodeproj` is generated from `project.yml` and git-ignored; rerun `xcodegen generate` after adding files.
- **Backend secrets:** `cp backend/.env.example backend/.env` and fill in `BAG_API_KEY`, `EP_ONLINE_API_KEY`, `MAPBOX_SERVER_TOKEN` and `MAPBOX_SECRET_TOKEN`. These never go in `Config/*.xcconfig`, which is copied into the app bundle.
- **Mapbox:** without a `pk.` token in `Config/Secrets.xcconfig` the app falls back to MapKit (`StoepMap` picks the provider).
- **Backend:** `STOEP_API_BASE_URL` empty (default) serves the bundled `SampleReports.json` (a "sample data" badge shows in Explore). Set it in `Secrets.xcconfig` to use the Ktor API, e.g. `STOEP_API_BASE_URL = http:/$()/localhost:8080` with `backend/` running (see [backend/README.md](backend/README.md)). Release builds: `STOEP_API_BASE_URL[config=Release] = …` for the deployed API, see *Deploy* there.
- **Stoep Pass:** two one-off, non-renewing products (`nl.stoep.pass.3m`, `nl.stoep.pass.6m`); the app computes expiry and stacks passes (`PassStore`). The Stoep scheme runs with `Stoep.storekit` for local purchases; a plain simulator launch has no products.

## Layout

| Path | What |
| --- | --- |
| `Stoep/App` | App entry, root/tab views, deep-link routing (`AppModel`) |
| `Stoep/Design` | Delft colour tokens (`StoepColor`), Manrope type styles (`StoepFont`), radii; shared with the share extension |
| `Stoep/Features` | Explore, Report sheet, Saved, About, Onboarding, Stoep Pass sheet |
| `Stoep/Store` | `PassStore` (StoreKit 2) |
| `Stoep/Map` | `MapState` + `MapProvider` (Mapbox, MapKit fallback) |
| `Stoep/Networking` | `StoepAPI` (`/v1/resolve`, `/v1/suggest`, `/v1/report`), live + sample clients |
| `Stoep/Models` | Report contract, `SavedHome` (SwiftData) |
| `Shared` | Listing URL parser and `stoep://` links, shared with the share extension |
| `StoepShare` | Share extension |
| `Stoep/Resources` | String Catalogs (en, nl), sample/onboarding JSON, assets |
| `backend` | Ktor API: `/v1/resolve`, `/v1/suggest`, `/v1/report/{bagId}` |

## Open items

- Data-layer tilesets (`MapLayerCatalog`) are empty until the import job publishes them.
- Pass prices in `Stoep.storekit` are placeholders; the products still need creating in App Store Connect. See [docs/app-store-checklist.md](docs/app-store-checklist.md).
- Terms and Privacy pages are in `docs/legal` (EN/NL) and need a legal review and GitHub Pages enabled before launch.
- App icon: Delft-tile draft in `Assets.xcassets` (generator in `docs/icon`); review before launch.

# Decisions

Notes per build step of SPEC v2 (26 Oct 2026). Newest first. Each entry says what was decided, why, and what was
confirmed against the live source.

## Data layers · schools and safety (2026-12-19)

Goal: fill `pass.schools` and `pass.safety` (the report contract had the fields, nothing filled them) from open sources
whose licence clearly allows use in a paid app. Checked live on 2026-12-19. Licences are as recorded in the
data.overheid.nl catalogue and the publishers' own catalogues (DUO's CKAN, the police's StatLine table description); I
did not read the licence deeds beyond the catalogue entries.

**What is built**

| Section | Source | Licence | How it is read |
| --- | --- | --- | --- |
| `pass.schools` | DUO Open Onderwijsdata: `adressen_bo`, `adressen_vo`, `adressen_so` (vestigingen of primary, secondary and special schools) | CC BY 4.0 (DUO CKAN `license_id: cc-by`, catalogue entry agrees) | PostGIS, loaded by `./gradlew importSchools` |
| `pass.safety` | Police "Geregistreerde misdrijven; soort misdrijf, wijk, buurt, jaarcijfers" (`47018NED`, police StatLine API on `dataderden.cbs.nl`) | CC BY 4.0 (catalogue), source line "© Politie" | Live OData query per report |
| residents for `per1000` | CBS Kerncijfers wijken en buurten 2025/2024/2023 (already used) | CC BY 4.0 | Live OData query per report |

Both CC BY sources need attribution: every report section carries a `sources` entry that the app prints as "Source: name,
date", and the About screen lists both with their licence.

**Left out, with the sections kept empty rather than guessed**
- **School inspection verdicts (`schools[].inspection`).** The Inspectie's "Oordelen" entries in the catalogue are Public
  Domain Mark, but they list no files and were last changed in 2020–2022, so there is nothing current to import. A
  verdict that is years old on a school is worse than none. `inspection` stays absent; the app says quality ratings are
  not included.
- **`internationalSchools`.** No open national register of international schools exists (DUO's data has no such flag).
  The usual lists are commercial or scraped from school sites, which I did not use. `null`, no `sources` entry.
- **Municipal or regional crime and "feeling safe" surveys.** The CBS victim surveys (85322NED and others) are by region,
  not by buurt, so they would not answer "this street". Not used.

**Schools**
- DUO publishes addresses, not coordinates. `importSchools` looks each distinct postcode and house number up in the BAG
  through the PDOK Locatieserver (the same keyless service the resolver uses) and stores the point. Ran against the
  real data: 8,616 vestigingen read, 8,533 placed in about 3.5 minutes, 83 skipped because the BAG search found no
  address with that postcode and number (reasons not investigated). The job aborts if fewer than 90% are placed, so a PDOK outage cannot wipe the
  table. A re-run replaces the table in one transaction.
- **Radius.** Primary and special schools within 1.5 km, secondary within 3 km (children cycle further to those), at most
  6 per group, nearest first, straight-line metres. `free.teasers.schoolsWithin1km` counts every kind within 1 km. These
  are product choices, easy to change in `PostgisSchools`.
- **Secondary level.** The contract has one `type` per school (`secondary_vmbo` or `secondary_havo_vwo`), but most (about 70% of
  the 1,633 vestigingen in DUO's file) teach several levels. `type` is `secondary_havo_vwo` if the school teaches any HAVO or VWO, and
  an **additive optional field `levels`** (`vmbo`, `pro`, `havo`, `vwo`, `bridge`) says exactly which, so a broad school
  is not shown as a pure gymnasium. The iOS model gained the same optional field.
- **Denomination** is returned as a code (`public`, `roman_catholic`, `protestant`, `reformed`, `islamic`,
  `anthroposophic`, `interconfessional`, `general_special`, `other`); the app translates the known ones and shows nothing
  for `other`, because DUO's free text is messy ("Samenwerking PC, RK", truncated names).
- School names are shown as DUO publishes them (they are names, not sentences).
- Not offered without a database (`DATABASE_URL`), like liveability; also not offered before the first import
  (`layer_import` has no `schools` row), so a fresh deployment shows locked rows without a count rather than "0 schools".

**Safety**
- **The figure** is crimes recorded by the police per 1,000 residents in the newest year with a published total (2025 on
  2026-12-19), the municipality's figure on the same basis, a trend and the three most common kinds as a share of the total.
  The trend compares with the year before: more than 10% either way is `up`/`down`, otherwise `flat`; a year with under 20
  crimes gives no trend.
- **Road accidents are not counted** (category `1.3.1`, "Ongevallen (weg)", is in the police total but is not a crime);
  taken off buurt and municipality alike. Sexual offences are hidden by the police at buurt level for privacy and
  are simply absent from the numbers.
- **Small areas.** A buurt with under 200 residents swings too much from year to year, so its wijk is used (`level: wijk`;
  the app says so). If the wijk is also under 200 or the police publish nothing, `safety` is `null` and the section is
  left out.
- **Residents** come from the Kerncijfers table of the same year (1 January), so the rate is consistent with the buurt
  boundaries. CBS and the police both use the 2026 buurt boundaries, matching the buurt code Locatieserver returns.
- **Category codes** are mapped from the police's numeric categories to codes the app labels (`bicycle_theft`,
  `home_burglary`, …, see `PoliceSafety.CATEGORY_CODES`). Environmental and administrative categories count towards the
  total but are never listed as a top category. Unknown codes are not shown by the app.
- **Caveat for the owner:** rates are per *resident*. City-centre buurten with many visitors, shops and bars score high
  (Keizersgracht 130C's buurt: 154 per 1,000 against 81 for Amsterdam) because the crime count includes incidents
  involving non-residents. The app's info text says so; a "safe/unsafe" label is deliberately not given.

**Pass gating and caching**
- Both sections live in the `pass` part, so they are removed per request without a verified Stoep Pass; `sources` and
  `free.teasers` (a school count, `safetyAvailable`) stay free, which is what the locked rows use. The cached report holds
  everything; reports cached before this change gain the sections after their 7 days expire.
- A failing lookup (police API down) marks `safety` unavailable and the report is not cached; a section with no data for
  the address is simply absent.

**Tests** run on recorded fixtures: `police-47018NED-*` (live responses for BU0363AC02, municipality totals, table info),
`duo-vestigingen{bo,vo,so}.csv` (excerpts of the open CSVs) and the matching `locatieserver-free-*` geocodes. The
PostGIS tests (import, distance lookup) run with `TEST_DATABASE_URL`.

**Not done / to confirm**
- The iOS code is written but **not compiled or run in this session** (no Xcode on this machine, and no hosted iOS runtime
  available); the Swift tests and the screenshots are for the pull request reviewer to run.
- `importSchools` needs a scheduled run (DUO updates monthly); nothing schedules it yet, same as `importLayers`.

## Erfpacht (leasehold) · not built, licence not clearly allowed (2026-12-19)

Goal: fill `free.expat.erfpacht` for Amsterdam addresses from the Amsterdam data API, after checking the licence. The
check failed, so nothing is shipped: `expat.erfpacht` stays `null` for every city and has no `sources` entry.

**What I checked** (live, 2026-12-19, `https://api.data.amsterdam.nl/v1/`, the dataset catalogue of 122 datasets)
- There is **no dedicated erfpacht dataset**. No dataset id, name or description in the catalogue mentions
  erfpacht except `brk2` (Basisregistratie Kadaster 2, copied into the Amsterdam API), which holds "beperkte rechten
  (zoals recht van erfpacht, opstal en vruchtgebruik)" and `erfpachtcanons` per cadastral object.
- **`brk2` has no licence.** The catalogue gives `terms_of_use.license: null`, the OpenAPI document gives
  `license.name: ""`, and its documentation page shows "Licentie: -". "Openbaar" appears there only as the
  authentication level (no key needed), which says who may call the API, not what a commercial app may do with the
  data. Compare `amsterdamCanon` and `huishoudelijkafval`, which do state a licence.
- The data is Kadaster's. The Kadaster sells per-parcel right and canon information; the BRK is also linked to owners
  (natural persons). Bulk or per-address reuse in a paid app would need the Kadaster's terms, which I did not find
  for this copy.
- Even with a licence, `brk2` would only give a cadastral right of erfpacht on the parcel. It does not say whether the
  canon is bought off ("afgekocht"), the tariff, or the end date. The app's yes/no would mix those cases, and a
  wrong "No" for an apartment right (appartementsrecht, with the erfpacht on the whole complex) is likely.

**Decision:** do not call the API, do not store anything from it. The contract field and the app row stay; the app
already hides the row when `erfpacht` is `null`, so no wrong "No" is shown for any city, Amsterdam included.
- The About screen listed "Gemeente Amsterdam · Erfpacht areas · CC BY 4.0" since the scaffold. I could not find
  that licence on any Amsterdam erfpacht dataset, and no data from it is used, so the line is removed.
- The sample reports (`SampleReports.json`) keep their `erfpacht` values; they are bundled demo data, not source data.

**Decision needed from the owner:** to ship this, get written confirmation from Gemeente Amsterdam (datapunt@amsterdam.nl)
or the Kadaster that the `brk2` rights and canon data may be used in a paid app, and decide what to show for
apartment rights. Then the plan is: query by BAG verblijfsobject to cadastral object, return `true` for Amsterdam
addresses with an erfpacht right, `false` only when the parcel is known and has none, and `null` ("no data") for every
other municipality (Locatieserver `gemeentecode` is not `0363`), tests on recorded fixtures.

## Data layers · flood, noise and liveability (2026-12-18)

Goal: build the data behind the Flood, Noise and Liveability layers and report sections, from open, licence-clean
sources only. Checked live on 2026-12-18 against Keizersgracht 130C.

**What is built**

| Section | Source | Licence (as recorded in the data.overheid.nl catalogue) | How it is read |
| --- | --- | --- | --- |
| `risks.floodDepthM` | Rijkswaterstaat ROR3 flood-hazard maps, "kleine kans" (about 1 in 1,000 years) maximum water depth | Public Domain Mark 1.0 | Live WFS point query (`ldo-geoserver.lizard.net`, run by Nelen & Schuurmans) |
| `risks.noiseDb` | RIVM Atlas Leefomgeving, Lden road traffic 2020 | Public Domain Mark 1.0 | Live WMS GetFeatureInfo, the layer the app already draws |
| `free.liveability` | Leefbaarometer 3.0, measurement 2020 (BZK), buurt scores and shapes, municipality score | CC0 1.0 | PostGIS, loaded by `./gradlew importLayers` |
| Liveability map layer | The same scores as a Mapbox vector tileset | CC0 1.0 | `./gradlew importTilesets` publishes `<owner>.stoep-liveability` |
| Flood map layer | The same ROR3 flood-depth map as live WMS raster tiles | Public Domain Mark 1.0 | `MapLayerCatalog.rasterTiles`, no import |

**Klimaateffectatlas: not used. Licence not clearly allowed.** The atlas FAQ says its data is CC BY 4.0 with
attribution ("Klimaateffectatlas, 2026") and that GIS files (GeoPackage, GeoTIFF) are free on request. But the
Esri Nederland web services that serve the flood-depth layer say separate "Esri Nederland Terms of Use" apply, and the
FAQ gives no licence per layer ("Some datasets have another licence"). I read this from the atlas FAQ and the
catalogue pages, not from the Esri terms themselves, and calling the services from a paid app is not clearly
covered. So flood depth uses ROR3 instead, and heat stress is left out (below). **Decision needed from the owner:** if
the heat map (2 m perceived temperature) is wanted, request the GeoPackage from the atlas ("Retrieving data" tab,
CC BY 4.0) and confirm the licence of that layer in writing.

**Left out, with the sections kept empty rather than guessed**
- **`heatStress`:** no open national source found. The Klimaateffectatlas heat map is the one above. Provincial heat
  maps (Zuid-Holland, Zeeland, Overijssel) are open but regional only, so a national lookup would mix methods. `null`,
  no `sources` entry.
- **`foundationRisk`:** found no open national dataset in the catalogue (the foundation-risk data sits with KCAF and
  municipalities). `null`, no `sources` entry.
- **Risk teasers** (`teasers.risksMediumOrHigh`) stay empty. The levels are set in the app, and two of the four risks
  have no data, so a count would be wrong.

**Deviations from "PostGIS layer import"**
- **Flood and noise are point lookups, not imports.** The ROR3 depth map is 7.0 million cells of 5 m for one scenario,
  and the noise map is a national 10 m raster (about 94 MB zipped). A point lookup against the publishers' own
  services gives the same number, needs no GDAL and no multi-GB table, and matches how RCE monuments are read. The
  cost is a dependency on two live services at report time (neither states an SLA); a failed lookup marks the
  section unavailable and the report is not cached. Revisit with an import if either service proves unreliable.
- **Liveability is imported into PostGIS and matched by location, not by buurt code.** The open scores use the 2020 CBS
  buurt codes (`BU03630201`); Locatieserver returns today's codes (`BU0363AC02`), and Amsterdam was renumbered, so a
  code join finds nothing. `ST_Contains` on the 2020 shapes finds Keizersgracht 130C in "Leliegracht e.o." (4.62
  against Amsterdam 4.18), the same buurt name CBS gives. A buurt split or merged since 2020 gets the score of the
  2020 area it lies in.

**Numbers**
- **Flood depth is a class midpoint.** ROR3 gives six depth classes (under 0.5 m, 0.5–1, 1–1.5, 1.5–2, 2–5, over 5),
  not metres. The report returns 0.25, 0.75, 1.25, 1.75, 3.5 and 5.0. An address outside every cell has no flooding
  in this scenario and gets `floodDepthM: null` (the app shows "No zones within 1 km"). Cells can overlap; the deepest
  class counts. The scenario is a product choice: "kleine kans" stands for the major flood the app describes.
- **Noise uses the 2020 Lden layer, not the newer 2022 one.** The app's map tiles come from a WMTS cache that only
  has the 2020 layer; the 2022 layer reads differently at the same point (56 against 49 dB). The report reads the
  layer the map draws so the number matches the colours. A value under 35 dB is treated as "no value" (`null`).
- **Liveability is the 2020 measurement.** Scores run 3.36–4.69 across buurten, so the app's 1–5 scale holds. BZK
  has published later measurements, but I found only the 2020 CSV and GeoPackage as open downloads in the
  catalogue. Buurten with under 100 residents have no score (`NA`) and are left out: no section, no `sources` entry.
- `sources` gets a `liveability` section (new; the app's `ReportSection` gains the case) and a `risks` entry that names
  both flood and noise sources. Without PostgreSQL the liveability section is not offered at all.

**Import job** (`app.stoep.imports`, Gradle tasks `importLayers`, `importTilesets`, `importAll`)
- `layers` streams the open-data zip only as far as the buurt GeoPackage (the zip is 670 MB; the grid files are
  never read), takes scores from the CSVs, and replaces the `liveability_*` tables in one transaction. Ran against the
  real data: 11,447 buurten and 355 municipalities in about 16 s.
- `tilesets` exports the buurten from PostGIS (simplified to 5 m, WGS84) and publishes through the Mapbox Tiling
  Service: tileset source, recipe, publish, then polls the job. **Not run against Mapbox**: it needs a secret token
  with `tilesets:write` and the account name (`MAPBOX_SECRET_TOKEN`, `MAPBOX_USERNAME`), which this session does not
  have. The calls follow Mapbox's published API and are tested against hand-written responses only. Tiling Service
  processing is billed per tileset area; check against the Mapbox plan.
- **App:** `MapLayerCatalog` now has `vectorTilesets` (liveability, owner from `MBXTilesetOwner`) and `rasterTiles`
  (flood). The liveability layer draws buurt polygons red to green on the same 3.5–5 scale as the sample map. Until the
  job has run and `MAPBOX_TILESET_OWNER` is set, liveability has no overlay (only the label), as before. Flood tiles
  are live from the same service as the number.
- About screen licences corrected: Leefbaarometer is CC0 (was shown as CC BY 4.0), RIVM noise and the new
  Rijkswaterstaat row are Public Domain Mark; the Klimaateffectatlas row is gone.
- **HTTP engine changed from CIO to the JDK client.** Ktor's CIO TLS stack failed the handshake with `data.rivm.nl`
  while curl worked, so the noise lookup failed in the running server. All sources were re-checked live afterwards.

**Not verified:** the Swift changes were not compiled or run (no Xcode in this session; Revyl is not available), and
the Mapbox publish was not run. Backend tests (71, no network) pass; the PostGIS import and lookup tests run when
`TEST_DATABASE_URL` is set and were run against PostgreSQL 14 with PostGIS 3.2 here.

## Backend · hosting and pass gating phase 2 (2026-12-18)

- **Hosting: Render**, as a Docker web service plus managed PostgreSQL with PostGIS, in Frankfurt (`backend/render.yaml`,
  `backend/Dockerfile`). Chosen because it runs a container and offers PostGIS as a managed database without
  operating Postgres ourselves, and a Blueprint keeps the config in git. Alternatives that fit the same image: Fly.io
  (cheaper, but Postgres is self-managed), Railway. Nothing is Render-specific except `render.yaml`. This was not
  deployed from the build session (no Render account access); the owner runs the Blueprint.
- **`pass` is withheld, not hidden** (SPEC v2 §11, phase 2). The backend returns `pass: null` (key omitted) unless
  `X-Stoep-Pass` carries a verified pass. The report cache keeps the full report and strips `pass` per request, with
  `Vary: X-Stoep-Pass` and `Cache-Control: private`, so one user's response is never another's.
- **Verification is offline**: the JWS carries its Apple certificate chain, which must end in the bundled Apple Root CA -
  G3 (fingerprint checked). No Apple key or App Store Server API credential is needed. Trade-off: refunds are not seen
  and a leaked JWS can be replayed; the App Store Server API (In-App Purchase key) would close both. Left for later.
- **Header holds the run of passes, not just one**, because stacked passes need every purchase to compute expiry.
  Signed transactions are about 4.5 KB, so the app sends the newest 3 of the current run, the server takes up to 4
  and Netty's header limit was raised to 32 KB. More than 3 stacked passes under-count the oldest, which shortens the
  expiry the server sees but never lengthens it.
- **Sandbox purchases count** by default (`STOEP_PASS_ENVIRONMENTS=Production,Sandbox`), because TestFlight and App
  Review buy in Sandbox. Drop it to `Production` once that no longer matters.
- **App:** the app sends `PassStore.passProof` and refetches the open report when it changes (a purchase, restore or
  expiry), since the backend sends a different report with and without it. Locks no longer depend on the `pass`
  part, which is now absent: `Report.lockedSections` reads the pass part if present, otherwise `sources`.
  Only sections the backend builds appear in `sources`, so locks for value and risks show up when those exist.
- **Tests:** `PassVerifierTest` and the pass cases in `ApiTest` use a fake Apple chain generated in the tests
  (`FakeApple`), because only Apple can sign real transactions. Real Apple signatures are untested until a TestFlight
  build is run against the deployment.

## Report · value section (2026-12-18)

**What was confirmed (2026-12-18)**

- **WOZ-waardeloket forbids automated retrieval.** The site's own text (bundled in its `main.js`, shown in its
  disclaimer and terms dialogs) says: "Het massaal of geautomatiseerd onttrekken van gegevens aan het
  WOZ-Waardeloket en/of het verstrekken aan derden is niet toegestaan", and that it is meant for citizens looking up
  individual homes, with a cap on lookups per period. Our backend would fetch and pass values on to users, so it is
  **not scraped**. The official WOZ API Bevragen (Kadaster) is limited to bodies with a legal task (OIN and
  PKIOverheid certificate), which Stoep is not. Per-home WOZ values are therefore not available to us;
  `free.valueLatest` and `pass.value.woz` stay empty, and a person looking up one home on the waardeloket is the
  only route. Reopen if the Kadaster offers a licence to commercial parties.
- **CBS has no price per m².** Searched the CBS catalogue (titles and summaries for koopwoning, WOZ, oppervlakte,
  verkoopprijzen, Woningvoorraad): no table with price per m² or average floor area per buurt. The Kadaster's
  price-per-m² figures are dashboards without a licence-clean open API. So the planned `cbs_m2` method is not built.
- **What is open (CBS, keyless OData, CC BY 4.0):** average WOZ value per buurt (Kerncijfers wijken en buurten,
  `GemiddeldeWOZWaardeVanWoningen`, x 1 000 euro, value date 1 January of the year before the table year, none for
  buurten under 20 homes or under 85 % known); CBS price index of existing homes, national, monthly
  (85773NED, 2020 = 100).

**What was built**

- `pass.value` = indicative range: buurt average WOZ (newest table that has one; the same rows the neighbourhood
  section reads) x price index at the latest month / index at January of its value date, minus and plus 10 %,
  rounded to 5 000 euro. `method` is `cbs_buurt_woz_indexed`; `woz` is empty. Example, Keizersgracht 130C: 871 000
  (1 Jan 2024) x 156.7 / 130.5 gives 940 000 to 1 150 000.
- **It describes a typical home in the buurt, not this home.** It does not use the home's size or type, and the
  10 % is a convention, not a measured error. The app labels it "Indicative, not a valuation" (already in place).
  Its source entry reads `CBS Kerncijfers wijken en buurten {year}; CBS Prijsindex bestaande koopwoningen`, dated
  with the price-index table's last-modified date.
- No range when the buurt has no average WOZ or CBS has no index for that January (section `null`, no `sources`
  entry). If CBS fails, `value` is `null` with `status: unavailable`, and the report is not cached.
- **Noticed, not changed:** the app's "Estimate" tooltip says "The latest WOZ value indexed with the CBS house price
  index", which is not what this range is. The wording needs updating on the iOS side.
- Tests use recorded fixtures (`cbs-85773NED-*`), no network.

## Layer focus · endless layer carousel (2026-10-28)

- The carousel keeps the selected layer centred, but the row used to be rebuilt around it, so on each change the
  button at one end jumped across to the other end. The user found the jump poor UX. It is now an endless strip: the
  buttons are identified by their place on the strip, not by layer, so a change slides the whole row. The button
  leaving fades out past one edge and the next layer fades in from the other, like a slot reel. Tapping a button two
  places away slides two steps, going the short way round. A brief try with a fixed row and a sliding disc was
  dropped because the user prefers the selection centred.
- The accent disc is on every button and only faded, and the glass stays on through the centre, so the selected
  look grows in with the slide; adding the disc on arrival made it pop in.
- The strip lays out seven buttons in a frame the width of five, so it never widens the screen. The two outside the
  row get no glass, because the glass container ignores opacity; an edge mask was tried and left a visible
  rectangle behind the glass.

## Map · sun study drawn like a sun-path diagram (2026-10-28)

- **The bead chain is gone.** Rows of tiny extrusions read as a jagged caterpillar, not a sun path. Following the
  user's reference, the path is one smooth orange line raised to the sun's height (`line-z-offset`), with a
  white-rimmed dot at each whole hour, bigger dots at sunrise and sunset, and the sun as a glowing disc
  (`symbol-z-offset`, so they float at their height and hide behind buildings).
- **What makes it read as 3D:** a thin white post from the ground up to each hour dot and to the sun (fill
  extrusions), and a dashed ground line from sunrise to sunset that the arc stands over. A ring marker sits on the
  building, and a white ray runs from it up to the sun.
- **Hour band instead of a fixed 90° sunny-side arc:** one segment per daylight hour just outside the ring, under where
  the sun is that hour, paler for the low morning and evening sun and deeper orange the higher it gets.

## Map · 3D sun study with a day–night loop (2026-10-27)

- **Truly 3D sun.** The sun path, the ray to the building and the sun were lines lifted with `line-z-offset`,
  which still render as flat ribbons facing the camera, so they looked 2D on the 3D map. They're now small floating
  fill extrusions (octagon blocks with a base and top height): a bead every 5 minutes along the path, beads every
  ~2.5 m up the ray, and a three-layer block "ball" for the sun. They keep their volume and height from any pitch.
  The ground ring, compass ticks and sunny-side arc stay flat on the ground, which is where they belong.
- **Light follows the sun** during a sun study: the Mapbox Standard light preset is day, dawn or dusk (sun within
  6° of the horizon, by morning or evening) or night (sun more than 4° below), on top of the directional light and
  shadows that already followed the sun.
- **Play loops day and night** until Pause: from the current time, wrapping past midnight, with night running three
  times faster than daylight so most of the loop shows the sun. Reduce Motion steps an hour at a time. The button
  reads "Play" / "Pause".

## Around you · complete per kind (2026-10-27)

Goal: when a user opens "Around you", every kind of place is shown, on the map and in the list.

- **One lookup per kind, so dense areas can't crowd a kind out.** The single "nearest 50 POIs" Tilequery returned
  only shops in the canal belt (all 50 within 143 m). Now:

  | Kind | Source | Radius | Kept |
  | --- | --- | --- | --- |
  | metro, tram, bus | Mapbox Tilequery, `transit_stop_label` | 1 km | 2 each |
  | train station | Search Box `train_station`, `maki == rail` (drops metro-only "rail-light" stops) | 3 km | 2, ≥300 m apart (one per station) |
  | supermarket | Search Box `supermarket`, `maki == grocery`, generic names ("Grocery store") dropped | 1 km | 3 |
  | park | Search Box `park`, `maki == park` and category `outdoors` (drops bowling, skate pool, pool) | 1.5 km | 2 |

  Primary schools stay out until DUO (step 6); Mapbox's "school" returned language courses.
- **Contract:** `NearbyPlace` gains `lat`/`lon`; `free.nearbySearched` lists each kind with its radius and
  `status: unavailable` if that kind's lookup failed. A kind with no places means "none within X". If every lookup
  fails, the whole section is unavailable. A partly failed result isn't cached.
- **App:** the report section and the layer card list every kind (grouped, all places, "None within 1 km" /
  "Not available right now"). The Around you map draws our own markers (one icon per kind, the home in Delft
  blue) instead of Mapbox/MapKit POI labels, so the map and the list match. The camera goes flat and zooms out
  until the farthest place fits clear of the side controls.
- **Cost:** about 4 Mapbox calls per new address (1 Tilequery, 3 Search Box), then cached 7 days. Search Box is
  billed per request beyond the free tier; check against the Mapbox plan with the real-estate licence quote.
- **Checked live:** Keizersgracht 130A (all six kinds), Amstelveen (no metro, no train within 3 km, shown as
  "none within"), Zwolle Markt (bus, train, supermarkets, parks).
- **Later (spec §10):** replace the live lookups with bulk imports (national stop list, DUO, OSM) after licence
  checks.

## Map · Building highlight without a pin (2026-10-27)

- **3D facades on.** Mapbox Standard's `show3dFacades` (SDK 11.33) is enabled in 3D, so buildings get procedural
  window facades where Mapbox has them. Textured custom buildings aren't possible in Standard; only famous
  landmarks have modelled textures (`show3dLandmarks`, on by default).
- **Highlight colour is Delft blue** (`AccentColor`, lighter in dark mode), per the brand file, after review: brick
  on the building didn't read as Delft. This supersedes step 5's "selected building is brick"; brick stays for
  works markers and pass marks.
- **Highlight instead of select.** The selected home uses the Standard `highlight` feature state with
  `colorBuildingHighlight` = the selected-building colour. Tried both: at report zoom levels `highlight` and `select` both paint the
  building one flat colour, so the windows don't survive either way. Kept `highlight` (switch in
  `MapboxMapView.buildingState`).
- **Right building.** The old code took the building drawn at the address's pixel, which in a pitched view can be
  the roof of the building in front. It now queries an area around the address and keeps the building whose
  footprint contains the address point. Checked against BAG: Keizersgracht 123 matches its pand exactly.
- **Known data limit.** Mapbox sometimes merges several canal houses into one building: for Keizersgracht 130C the
  lit block spans roughly numbers 124–132A. The highlight is then the Mapbox building that contains the address,
  not the exact BAG pand. Drawing the BAG pand footprint ourselves (the backend already reads it) as our own
  extrusion would fix this.
- **No pin for the open home, anywhere.** After review the fallback pin was dropped too: the open home never gets a
  pin (Explore, 2D, MapKit, onboarding). The building highlight marks it; where Mapbox finds no building, the
  camera framing and the report sheet do. Saved homes keep small pins, and works markers stay. Switching homes
  clears the old highlight at once and ignores late answers for a home that's no longer selected.

## Step 5 · Brand check (2026-10-27)

**Brand source:** the Delft design spec (`DESIGN_SPEC.md`, §2) is the brand file SPEC v2 §4.1 asks to confirm
against. The app's colour sets match it exactly; SPEC v2's values are approximate ("≈").

| Token | SPEC v2 (≈) | Brand file = app (light / dark) | Decision |
| --- | --- | --- | --- |
| `AccentColor` (brandPrimary) | `#1F3A93` / `#6E8EF5` | `#2340A0` / `#7B97F0` | Keep brand file |
| Dark `Background` | `#0B1324` | `#0B1022` (surfaces `#141A33`, tiles `#1C2442`) | Keep brand file |
| `Brick` | `#B5452E` | `#B8492A` / `#E0764F` | Keep brand file |

- **Contrast (measured):** every text token (`Ink`, `InkSecondary`, `AccentText`, risk texts) passes WCAG AA on
  every ground (`Background`, `Surface`, `Tile`, `GroupedBackground`) in both modes. Lowest pairs: `OnBrick` on
  `Brick` 5.2:1 (light), `AccentText` on `AccentTint` 5.2:1 (dark). `StoepDesignTests` now asserts these, so a token
  change that breaks AA fails the build's tests.
- **Typography:** already compliant. All text uses Manrope through `Font.stoep`, built on
  `Font.custom(_:size:relativeTo:)`; number styles (`value`, `caption`, `source`, …) use `.monospacedDigit()`. Body
  and callout keep proportional figures for running copy; numbers are never set in those styles.
- **Fixed sizes:** no text uses a fixed size. SF Symbols that sit inline with text (lock glyph, chevrons, pass-sheet
  rows, search pin, empty-state icon) now scale with Dynamic Type via `scaledSymbol(size:weight:relativeTo:)`.
  Icons inside fixed-size controls (44 pt Save, map controls, 36–40 pt icon wells) stay fixed so the controls keep
  their shape; their labels still scale.
- **Decision: brick follows SPEC v2, not the brand file.** The brand file says brick is "the Save button only".
  SPEC v2 (newer, the single source of truth) says brick is for the selected building, upcoming-works markers and
  the pass badge. So: the selected building was made brick (since reverted to Delft blue, see "Building highlight
  without a pin"), Save is a Delft blue circle (`AccentColor` with `OnAccent` heart), and brick is also used for the lock glyph, the "Best value" badge
  and the active-pass seal. Revert by switching `MapState.selectedBuildingColor` and `SaveButton` back if the brand
  file should win.
- Checked in the simulator in light and dark against the local backend.

## Step 4 · Onboarding v2 (2026-10-27)

- **Page 3 is now "See what's coming next door".** The v1 risk-layer page (flood/heat/noise chips and their sample
  cells) is gone. Three sample works markers (`hammer.fill` on the brick accent, `MapPin.Kind.works`) sit around
  the sample house; tapping one shows a glass card with the type and status as labels, date, distance and the
  notice title verbatim (2 lines). The card is marked "Sample".
- **Sample permits are bundled** in `Onboarding.json` (`permits`) with the same codes as `Report.WorkItem`. Their
  titles imitate published notices and say so in the file's `_comment`; there is no link, because there is no real
  notice behind them. Titles stay Dutch in both languages, like real notice titles.
- **Work type/status labels** (`Stoep/Features/Report/WorksLabels.swift`) cover every §8.1 code in EN and NL, with a
  logged fallback for unknown codes. Step 8 reuses them.
- **Page 4 copy:** "Free report. Pay once for the rest." / "No subscription. A Stoep Pass covers your whole
  search." The hint stays "Drag the sheet up".
- **Locked rows visible at medium.** §5 says page 4 shows locked rows at the medium detent, but step 3 only locked
  sections at large. The medium detent now shows a `PassSummary` under the header: locked rows ("Value history,
  neighbourhood figures and risks") without a pass, a "Stoep Pass active" chip with one. This also gives Explore the
  §3 "pass status chip" at medium. In onboarding the rows have no buy action.
- Onboarding still ends in Explore (since step 2) and makes no API calls.
- **Noticed, not fixed:** page 1 reacts to taps a few seconds late in the simulator while the orbit animation runs
  (a camera move every 33 ms). The sample house pin also appears to sit on Rozengracht rather than on Bloemgracht; its coordinate in the sample data may need checking.

## Step 3 · Gating (2026-10-26)

**Without an active pass, `ReportView` renders `report.freeOnly`** (the `pass` part removed). Every section then
shows exactly the free data, and the merged accessors from step 1 can't leak pass data. The hidden `pass` part is
passed to sections only to decide where a lock goes; it is never displayed.

- **Locked content** (`Stoep/Features/Report/LockedContent.swift`): lock glyph in brick, one teaser line, a
  `.redacted(reason: .placeholder)` body and "Unlock with Stoep Pass". VoiceOver reads the teaser plus "Locked. Part
  of Stoep Pass." Tapping logs `locked_section_tapped {section}` and opens the pass sheet through the
  `\.openPassSheet` environment action. In the onboarding sample the action is `nil`, so locks are visible but not
  tappable.
- **Per section:** Value shows the latest WOZ free, then locked rows for history and the estimate (the whole
  section locks if only pass data exists). Neighbourhood shows name and liveability free, stats locked. Risks is
  fully locked with the `risksMediumOrHigh` teaser ("2 risks rated medium or high", plural-aware), or a plain list
  of what's included when the count is unknown. The header shows "WOZ {year}: €…" instead of the estimate range.
- **Teasers are never invented.** A count only appears when `free.teasers` has it. Works, schools and safety have
  no locked section yet: they have neither UI nor data until steps 6–8. The backend sends no teasers because it
  has no risks, works, schools or safety source yet.
- **Decision: flood and noise numbers stay free on the map.** §6.2 makes the flood and noise *layers* free but
  *risks* pass-only. The "On the map" tiles and the flood/noise layer cards describe what the free layer shows at
  this address, so they read the full report. Heat stress and foundation risk, which have no free layer, appear
  only in the locked Risks section. Revisit if the flood/noise numbers should lock too.
- **No pass-only layers exist yet.** Lock glyphs on the upcoming works and schools layers come with steps 6 and 8.
- **Saved homes** store what the user saw (`SaveButton` gets the gated report), so a free save has no value range.
- Buying a pass flips `\.passActive`, and the open report re-renders unlocked without a restart.
- **Test hygiene:** `SKTestSession` purchases persist in the app's local StoreKit store on the simulator, so a
  test purchase made the app look like it had a pass. `PassStoreTests` now clears transactions after each test.
  If a simulator still shows an active pass after the tests, reinstall the app.
- Checked in the simulator against the local backend (Keizersgracht 130C): stats locked with the teaser, and the
  lock opens the pass sheet.

## Step 2 · Stoep Pass (2026-10-26)

**`PassStore` replaces `SubscriptionStore`** (`Stoep/Store/PassStore.swift`). Two non-renewing products in
`Stoep.storekit`, `nl.stoep.pass.3m` (90 days) and `nl.stoep.pass.6m` (180 days); the subscription group, trial and
`paywallEnabled` flag are gone. Prices in the StoreKit file (€19.99 / €29.99) are placeholders for local testing;
the app only shows `product.displayPrice`.

- **Deviation: `Transaction.all`, not `currentEntitlements`.** Apple documents `currentEntitlements` as returning
  the *latest* transaction per non-renewing product, so a second 3-month pass would hide the first and break
  stacking. `refresh()` reads `Transaction.all`, keeps verified, non-revoked pass transactions and folds them in
  purchase order: `expiry = max(expiry, purchaseDate) + duration`. Days are added in a UTC Gregorian calendar.
- **Refresh points:** on launch, whenever the scene becomes active (expiry is computed on the device), after each
  purchase, after Restore, and on every `Transaction.updates` event. Every verified transaction is finished after
  state is updated.
- **Gating hook:** `\.passActive` environment value, injected from `PassStore` in `StoepApp`. Nothing is locked yet;
  step 3 adds locked sections. Every map layer that exists today is free in v2, so the v1 layer gate is removed.
- **Pass sheet** (`Stoep/Features/Pass/PassSheet.swift`) is a normal sheet opened from Saved and About (and later
  from locked sections via `ExploreModel.presentPassSheet(from:)`). Pending purchases, failures and an empty restore
  show inline, never as alerts. "Best value" badge uses the brick accent.
- **Saved status card** shows not bought / active until {date} / last 14 days ("Still searching?") / ended on
  {date}. Not built yet: the opt-in local reminder 3 days before expiry (§6.3).
- **Onboarding** ends in Explore; Skip and Continue no longer open a paywall.
- **Analytics:** removed `paywall_shown`, `trial_started`, `subscribed`; added `pass_sheet_shown {source}`,
  `pass_purchased`, `pass_extended`, `pass_restored`.
- **Strings:** v1 trial/subscription strings removed from `Localizable.xcstrings`; new pass strings added with NL.
- **Tests:** `PassExpiryTests` covers single, back-to-back, gap, overlapping and out-of-order purchases.
  `PassStoreTests` buys both passes in an `SKTestSession` loaded from `Stoep.storekit`.
- **Before launch:** create both products in App Store Connect with EN (UK) and NL names, enrol in the Small
  Business Program, and set real Terms/Privacy URLs (`Legal`).

## Step 1 · Data contract (2026-10-26)

**Report is split into `free` and `pass`** on the backend (`backend/src/main/kotlin/app/stoep/report/Report.kt`)
and iOS (`Stoep/Models/Report.swift`), following §11. Types for the new sections (`works`, `schools`,
`internationalSchools`, `safety`) and `free.teasers` exist on both sides now so later steps only fill them.

- **Phase 1 entitlement (§10.1):** the backend always returns `pass`. iOS treats `pass == nil` as "no pass data",
  so phase 2 (backend sends `pass: null` without a valid `X-Stoep-Pass`) needs no app change.
- **`null` vs unavailable:** a section whose source *failed* is `null` and gets a `sources` entry with
  `"status": "unavailable"` (iOS: `SourceRef.isUnavailable`). A section with *no source yet* (value, liveability,
  risks, works, schools, safety) or whose key is unset (energy, nearby) is `null` with no `sources` entry, so the
  app can tell "try again" from "not offered". A failed monument lookup only empties `building.monument`.
  Reports with any failed lookup are not cached.
- **Deviation: neighbourhood name in `address`.** §11 puts `buurtCode` in `address` and `name` only in
  `pass.neighbourhood`, but the free header, Saved and Recent rows show the neighbourhood name. It is a public place
  name, not pass data, so `address` also carries `buurtName`. `pass.neighbourhood.name` is still filled.
- **Teasers are `null` until their source exists.** Spec rule "never fake data in the teaser": the backend sends
  `teasers: {}` today. Sample data counts `risksMediumOrHigh` from `heatStress` and `foundationRisk` only (flood
  depth and noise are numbers, not levels); revisit when risks are built.
- **iOS views unchanged for now.** `Report` keeps read-only accessors (`building`, `energy`, `value`,
  `neighbourhood`, `risks`, `nearby`, `expat`) that merge both parts, so a report with a pass looks as before.
  Without `pass`, `value` falls back to `free.valueLatest` and neighbourhood stats are empty. Step 3 (gating)
  replaces these per section with locked previews.
- `SampleReports.json` was migrated to the new shape (same data).

### Sources confirmed so far (from the backend scaffold, 2026-10-25)

| Source | Finding |
| --- | --- |
| PDOK Locatieserver v3.1 | Keyless. `free`/`suggest` with `fq=type:adres`; returns `buurtcode`, `buurtnaam`. |
| PDOK BAG OGC API v2 | Keyless. `verblijfsobject?identificatie=` (use, area, `pand.href`), `pand/items/{id}` (build year, unit count, footprint). Used instead of BAG Individuele Bevragingen; `BAG_API_KEY` unused. |
| CBS Kerncijfers wijken en buurten | Keyless OData v3. Tables 86165NED (2025), 85984NED (2024), 85618NED (2023). Column keys carry per-table `_NN` suffixes. Income lags about two years. |
| RCE monuments | PDOK WFS `ps-ch:rce_inspire_points`, namespace `nlps-rijksmonumenten`. Points sit on BAG addresses; monument = point inside the pand footprint. |
| EP-Online | API v5, `Authorization` header = key. 401 without key. Fields `Energieklasse`, `Registratiedatum`. |
| Mapbox | Tilequery on `mapbox.mapbox-streets-v8` (`transit_stop_label`, `poi_label`) for nearby places; server token. |

Still to confirm in later steps: Officiële Bekendmakingen, DSO, DUO, Inspectie, police/CBS crime, brand colours.

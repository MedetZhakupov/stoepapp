# Decisions

Notes per build step of SPEC v2 (26 Oct 2026). Newest first. Each entry says what was decided, why, and what was
confirmed against the live source.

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

Still to confirm in later steps: WOZ terms, Leefbaarometer, Klimaateffectatlas licence (flood depth is
Esri-licensed), Officiële Bekendmakingen, DSO, DUO, Inspectie, police/CBS crime, CBS price index, brand colours.

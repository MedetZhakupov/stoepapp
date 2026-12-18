# App Store launch checklist

What only the account holder can do, plus drafted listing text. Prepared 2026-12-18. Nothing here has been done in
App Store Connect; this repo cannot reach it.

Bundle ID: `com.medetzhakupov.stoep` (share extension `…stoep.StoepShare`). Version `0.1.0` (build 1) in `project.yml`;
`CFBundleShortVersionString` in `Info.plist` reads 1.0 but is overridden by `MARKETING_VERSION` when XcodeGen builds.

## 0. Before you touch App Store Connect

- [ ] **Legal review** of `docs/legal/*` by a lawyer. Fill every highlighted `[…]` field: business name, KvK number,
      address, privacy contact email, hosting provider and location, log retention, court venue.
- [ ] **Publish the pages.** The app links to `https://medetzhakupov.github.io/stoepapp/legal/…` (`Legal` in
      `AboutView.swift`). That works after this branch is merged and GitHub Pages is enabled (repo Settings → Pages →
      Deploy from branch `main`, folder `/docs`). Or host them on your own domain and change `Legal.base`. Apple needs
      a live Privacy Policy URL, and the Terms URL if you use a custom EULA.
- [ ] **Confirm what the backend does.** The policy says: request logs (time, path, status, IP), 7-day report cache
      keyed by BAG ID with no listing link stored, no third-party analytics. Check the deployed server matches, and
      that the logs don't keep query strings (`sourceUrl` carries a listing link).
- [ ] **Mapbox telemetry.** The policy says Mapbox receives map requests from the device. Check the Mapbox Maps SDK's
      telemetry setting and your Mapbox agreement; adjust the policy and the privacy labels if needed.
- [ ] Join the Apple Developer Program; set `DEVELOPMENT_TEAM` in `project.yml`; sign in Xcode for both targets.
- [ ] Enrol in the **App Store Small Business Program** (lower commission).
- [ ] Put the production API URL in `Config/Secrets.xcconfig` (`STOEP_API_BASE_URL`, **https**) and a production Mapbox
      public token. A release build with an empty URL ships the sample-data badge.
- [ ] Review the app icon (`Assets.xcassets/AppIcon`, regenerate with `docs/icon/generate_icon.py`).
- [ ] Check the Mapbox plan/licence covers a commercial app and the Search Box per-request cost (see `decisions.md`).
- [ ] Check the licence terms of each data source listed in About, especially Klimaateffectatlas (Esri-licensed flood
      depth) and Leefbaarometer, before those sections go live. Some are "not built yet" per the backend README.

## 1. Create the app record

App Store Connect → Apps → + New App. Platform iOS; name `Stoep` (check it's free; have a fallback such as
"Stoep: woningrapport"); primary language English (UK) or Dutch (your call; add the other as a localisation);
bundle ID above; SKU e.g. `stoep-ios`.

Category: **Lifestyle** or **Utilities**; Lifestyle is the better fit. Alternatives: Reference, Productivity.
Age rating questionnaire: all "None" gives 4+. Content rights: you use public/open data and Mapbox; answer that you
have the rights and be ready to explain.

## 2. In-app purchases: two non-renewing subscriptions

App Store Connect → the app → Monetization → Subscriptions is for auto-renewing. **Non-renewing** products are created
under **In-App Purchases → + → Non-Renewing Subscription**. Create exactly:

| Reference name | Product ID | Duration the app assumes |
| --- | --- | --- |
| Stoep Pass · 3 months | `nl.stoep.pass.3m` | 90 days (`PassStore`) |
| Stoep Pass · 6 months | `nl.stoep.pass.6m` | 180 days |

IDs can't change or be reused once created. For each product:

- [ ] Price: **decide** (options below). Pick a price tier per storefront; set the base territory to the Netherlands.
- [ ] Localisations: English (U.K.) and Dutch. Display name and description (the 80/45-character limits apply; the
      drafts in `Stoep.storekit` fit). Family Sharing: off (as in the StoreKit file).
- [ ] Review screenshot of the Stoep Pass sheet, and review notes ("Non-renewing, unlocks report sections for 90/180 days").
- [ ] Availability: all territories you launch in. Tax category: the default for digital apps.
- [ ] Submit the products **with the first app version** (they ride along with the build for review).

**Price options** (not decided; pick one set, in EUR, using the nearest Apple tier):

| Option | 3 months | 6 months | Idea |
| --- | --- | --- | --- |
| A, light | €9.99 | €14.99 | Impulse price; 6 months at 1.5× |
| B, middle | €14.99 | €24.99 | Roughly one cheap report-site month per period |
| C, as in `Stoep.storekit` | €19.99 | €29.99 | Placeholder values; strong "best value" nudge for 6 months |
| D, premium | €24.99 | €39.99 | If risk/value data gets licensed content and costs |

Consider: a home search often runs 3 to 6 months, per-report cost to you is a few Mapbox calls, and the 6-month price
should be clearly under 2× the 3-month price for the "Best value" badge to be true.

## 3. Localisations (store page)

Add **English (U.K.)** and **Dutch**. Fields per language: name, subtitle (30), promotional text (170), description
(4000), keywords (100, comma-separated, no spaces), support URL, marketing URL (optional), what's new, copyright.
Drafts are in section 8.

- Support URL: required, must be live. A page or mailto-backed page; GitHub Pages can host a simple one.
- Privacy Policy URL: `…/legal/privacy.html` (EN) and `…/legal/privacy-nl.html` (NL; set per localisation).

## 4. App Privacy ("nutrition labels")

App Store Connect → App Privacy. Suggested answers from what the code and backend do. **Confirm against the final
backend and the Mapbox SDK before submitting**; wrong labels are a rejection reason.

- Do you or third parties collect data? **Yes** (data leaves the device to your server and Mapbox).
- **Tracking: No.** No data linked across other companies' apps/sites; no ads; no ATT prompt needed.

| Data type | Collected? | Linked to identity? | Used for tracking? | Purpose |
| --- | --- | --- | --- | --- |
| Search history (typed addresses, shared listing links; sent to the server) | Yes | No (no account; IP only in logs) | No | App Functionality |
| Other user content / Usage data: none beyond the above | Review | | | |
| Identifiers (IP address in server and Mapbox logs) | Review: treat as Yes if logs keep IP | No | No | App Functionality |
| Diagnostics (Mapbox SDK telemetry, if enabled) | Review | No | No | App Functionality / Analytics (Mapbox) |
| Purchases | **No** (Apple handles payment; Stoep gets no data) | | | |
| Location, contacts, photos, health, financial info, contact info | **No** | | | |

"Search history" is the closest fit for addresses the user looks up; some reviewers prefer "Other User Content".
Both are fine if the policy matches.

Also: the Privacy Policy URL, and (if you want) "Privacy Choices URL" left empty.

## 5. Screenshots

Required sizes now: **6.9" iPhone** (1320×2868 or 1290×2796); a 6.5" set is optional if 6.9" is provided. iPhone only
(`TARGETED_DEVICE_FAMILY: "1"`), so no iPad shots. Portrait only. Up to 10 per localisation, at least 1; 5 to 6
recommended. Take them in the simulator in EN and NL, with the real backend and a well-known address (Keizersgracht, Amsterdam).

Suggested shots:
1. Explore map with the highlighted home and the report sheet at medium
2. Share-sheet flow: sharing a listing link into Stoep
3. Layer carousel: flood or noise layer
4. Sun study with the sun path
5. "Around you" with places
6. Stoep Pass sheet (free vs locked; no subscription message)

Optionally an app preview video (15 to 30 s). Don't show a real listing site's branding in shots.

## 6. Build, TestFlight

1. `xcodegen generate`, open in Xcode, set the team, **Release** scheme.
2. Bump `CURRENT_PROJECT_VERSION` for every upload; `MARKETING_VERSION` for each release.
3. Product → Archive → Distribute → App Store Connect → Upload. Export-compliance is already answered
   (`ITSAppUsesNonExemptEncryption: false`).
4. TestFlight: add yourself as an internal tester (instant, up to 100). Test: purchase flow with a sandbox Apple
   Account (both passes, stacking, Restore), the share extension, onboarding, Dutch and English, dark mode, a clean
   install pointing at the production API.
5. External testing needs a short Beta App Review; add beta description and feedback email. Optional.
6. Choose the build in the app version, submit for review. Release: manual or automatic.

## 7. Review notes (paste into App Review Information)

> Stoep gives a first impression of a Dutch home from public open data. No sign-in is needed; leave the demo account
> fields empty and untick "Sign-in required".
>
> To test: open Explore, type "Keizersgracht 130" and pick a result (or share a listing link from Safari to Stoep via the
> share sheet; the app reads only the address from the link text and never loads the listing page).
> The free report shows building data, energy label and nearby places. "Stoep Pass" (About → Stoep Pass, or any locked
> row) is a one-off, non-renewing in-app purchase (3 or 6 months) that unlocks the value and neighbourhood sections.
> There is no subscription and no auto-renewal. Restore Purchases is in About.
>
> Data sources are listed in About → Data sources. Values are indicative, not a valuation, and the app says so.
> The app uses no location, camera, microphone, contacts or notifications. Backend: `<production URL>` (please make sure
> it is up during review).

- Contact info: your name, phone, email for the reviewer.
- Make sure the backend is live and reachable from Apple's review network (not `localhost`), and the sample-data badge is off.
- Guideline 3.1.1: purchases must use IAP (they do). 5.1.1: privacy URL in app and in metadata (About screen links both).
- Guideline 4.2 (minimum functionality) and 5.2 (IP): the review notes above address data licensing; keep the About data-source list.

## 8. Drafted listing text

### English (U.K.)

**Name:** Stoep
**Subtitle (≤30):** Know the home before you bid
**Promotional text (≤170):** Share a Dutch listing link or type an address and see a 3D map, energy label, flood and noise, what's nearby and more. Built on open data.
**Keywords (≤100):** house,home,buy,rent,address,map,energy label,flood,noise,Dutch,Netherlands,BAG,property,report
**Description:**

> Stoep is a first look at any Dutch home, before the viewing.
>
> Share a listing link from your favourite house-hunting site, or type an address. Stoep reads only the address from
> the link, never the listing page, and builds a report from open data.
>
> • A 3D map with the home highlighted
> • Building facts: build year, living area, use, monument status
> • Energy label
> • Around you: stations, stops, supermarkets and parks, with distances
> • Map layers for flood, noise and more, and a sun study that shows where the sun is through the day
> • Save homes and come back to them. They stay on your device
>
> Stoep Pass unlocks the rest: value history, neighbourhood figures and risks. Buy it once for 3 or 6 months. No
> subscription, no auto-renewal. Stack passes if your search takes longer.
>
> No account. No ads. No tracking.
>
> Data comes from PDOK, Kadaster BAG, CBS, RVO EP-Online, RCE and others, as listed in the app. Values are
> indicative, not a valuation. Always check with a surveyor, agent or notary before you make an offer.

**What's new (1.0):** First release.
**Support / privacy:** see section 3.

### Dutch (nl)

**Naam:** Stoep
**Ondertitel (≤30):** Ken de woning vóór je biedt
**Promotietekst (≤170):** Deel een woninglink of typ een adres en zie een 3D-kaart, energielabel, wateroverlast en geluid, voorzieningen in de buurt en meer. Gebouwd op open data.
**Zoekwoorden (≤100):** huis,woning,kopen,huren,adres,kaart,energielabel,overstroming,geluid,Nederland,BAG,woningrapport
**Beschrijving:**

> Stoep is een eerste blik op elke Nederlandse woning, nog vóór de bezichtiging.
>
> Deel een link van je favoriete woningsite of typ een adres. Stoep leest alleen het adres uit de link, nooit de
> advertentiepagina, en maakt een rapport van open data.
>
> • Een 3D-kaart met de woning gemarkeerd
> • Gebouwgegevens: bouwjaar, woonoppervlak, gebruiksdoel, monumentstatus
> • Energielabel
> • In de buurt: stations, haltes, supermarkten en parken, met afstanden
> • Kaartlagen voor water, geluid en meer, en een zonnestudie die laat zien waar de zon de hele dag staat
> • Bewaar woningen en kom er later op terug. Ze blijven op je toestel
>
> Met een Stoep Pass ontgrendel je de rest: waardeverloop, buurtcijfers en risico's. Eenmalig te koop voor 3 of 6 maanden.
> Geen abonnement, geen automatische verlenging. Heb je meer tijd nodig, dan stapel je passen.
>
> Geen account. Geen reclame. Geen tracking.
>
> De gegevens komen van PDOK, Kadaster BAG, CBS, RVO EP-Online, RCE en anderen, zoals vermeld in de app. Waarden zijn
> indicatief en geen taxatie. Raadpleeg altijd een taxateur, makelaar of notaris voordat je een bod doet.

**Wat is er nieuw (1.0):** Eerste versie.

Caveat: the description lists features the backend README marks "not built yet" (value, risks, liveability). **Trim
the text to what is live at submission**; Apple rejects metadata that promises missing features.

## 9. Placeholders left in `Stoep.storekit`

This file is for local testing only and never ships; App Store Connect holds the real products.

| Field | Placeholder | Action |
| --- | --- | --- |
| `displayPrice` (both products) | `19.99` (3m), `29.99` (6m) | Replace with the price you decide (section 2) so local testing matches |
| `internalID` | `6740000101`, `6740000102` | Local only; ignore |
| `settings._applicationInternalID` | `6740000000` | Local only |
| `settings._developerTeamID` | empty | Fill with your Team ID if you want Xcode to sync products |
| `appPolicies.eula` | empty | Empty = Apple's standard EULA; leave unless you use a custom one |
| `appPolicies.policies[0].policyText` / `policyURL` | empty (`en_US`) | Set `policyURL` to the live privacy URL; optionally add an `nl` entry |
| `localizations` | EN `en_US` and `nl` descriptions | Compare with the text you enter in App Store Connect; keep them identical |
| `_storefront` | `NLD` | Fine |
| `referenceName` | "Stoep Pass · 3 months" | Match the reference name in App Store Connect |

## 10. Submit

- [ ] Version page complete in EN and NL (text, screenshots, build selected)
- [ ] App Privacy published; age rating done; pricing: app **Free**; availability: Netherlands (add others later)
- [ ] Both IAPs "Ready to Submit" and attached to the version
- [ ] Review notes and contact info filled; backend live
- [ ] Add for Review → Submit. Typical review is 1 to 2 days; plan for one round of questions.

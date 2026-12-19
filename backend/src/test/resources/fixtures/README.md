# Test fixtures

Recorded on 2026-10-25 from the live, keyless services (no live calls run in tests):

- `locatieserver-*`: PDOK Locatieserver v3.1 (`free`, `suggest`, and a lookup by `adresseerbaarobject_id`).
- `bag-*`: PDOK BAG OGC API v2 (`verblijfsobject` by `identificatie`, `pand` by item ID).
- `cbs-*`: CBS OData v3 `TypedDataSet` rows for `BU0363AC02` and `TableInfos` for the 2023–2025 Kerncijfers tables.
- `rce-*`: RCE `ps-ch:rce_inspire_points` WFS GetFeature for the bounding box of a pand.

- `mapbox-tilequery-transit-*`: Mapbox Tilequery on `mapbox.mapbox-streets-v8`, layer `transit_stop_label`
  (recorded 2026-10-27).
- `mapbox-searchbox-{category}-*`: Mapbox Search Box category search for `train_station`, `supermarket` and `park`
  (recorded 2026-10-27). Access tokens are not stored in the files.
- `cbs-85773NED-*`: CBS OData v3 price index of existing owner-occupied homes (2020=100), months from 2022-01, and
  `TableInfos` (recorded 2026-12-18).

- `ror3-{lon}-{lat}.json`: Rijkswaterstaat ROR3 WFS `t1000_maximale_waterdiepte` point query (Keizersgracht 130C, dry; a
  Gorinchem polder point, class 5). `rivm-noise-{lat}-{lon}.json`: RIVM WMS GetFeatureInfo on
  `rivm_20220601_Geluid_lden_wegverkeer_2020` (Keizersgracht 130C 49 dB, 37 dB, and 0 over the IJsselmeer). All recorded
  2026-12-18; the `timeStamp` field is removed.
- `leefbaarometer-*`: excerpts of the BZK open data, measurement 2020 (CC0): `buurt 2020.gpkg` reduced to three buurten
  (Leliegracht e.o., Felix Meritisbuurt, and Bosplan Tuikwerderrak, whose score is `NA`), and the matching rows of the buurt
  and gemeente score CSVs for 2018 and 2020.
- `police-47018NED-*`: police open data "Geregistreerde misdrijven per wijk en buurt" (CBS StatLine API on
  `dataderden.cbs.nl`), `TypedDataSet` rows for BU0363AC02 (2023-2025, every category) and the municipality totals
  (`0.0.0` and road accidents `1.3.1` for GM0363), and `TableInfos` without the long texts. `cbs-86165NED-GM0363.json`: its
  residents. Recorded 2026-12-19.
- `duo-vestigingen{bo,vo,so}.csv`: rows of DUO's open `vestigingen*.csv` (adressen_bo, adressen_vo, adressen_so; CC BY 4.0)
  for ten schools in Amsterdam, with the full header. `locatieserver-free-{postcode}-{number}.json`: the PDOK search for
  each of their addresses. Recorded 2026-12-19.

Written by hand from the published schema:

- `ep-online-*`: EP-Online API v5 `PandEnergielabel/AdresseerbaarObject` (schema `PandEnergielabelV5`).

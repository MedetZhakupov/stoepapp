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

Written by hand from the published schema:

- `ep-online-*`: EP-Online API v5 `PandEnergielabel/AdresseerbaarObject` (schema `PandEnergielabelV5`).

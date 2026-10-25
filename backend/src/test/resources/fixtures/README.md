# Test fixtures

Recorded on 2026-10-25 from the live, keyless services (no live calls run in tests):

- `locatieserver-*`: PDOK Locatieserver v3.1 (`free`, `suggest`, and a lookup by `adresseerbaarobject_id`).
- `bag-*`: PDOK BAG OGC API v2 (`verblijfsobject` by `identificatie`, `pand` by item ID).
- `cbs-*`: CBS OData v3 `TypedDataSet` rows for `BU0363AC02` and `TableInfos` for the 2023–2025 Kerncijfers tables.
- `rce-*`: RCE `ps-ch:rce_inspire_points` WFS GetFeature for the bounding box of a pand.

Written by hand from the published schemas, because the services need a key:

- `ep-online-*`: EP-Online API v5 `PandEnergielabel/AdresseerbaarObject` (schema `PandEnergielabelV5`).
- `mapbox-tilequery-*`: Mapbox Tilequery on `mapbox.mapbox-streets-v8`, layers `transit_stop_label` and `poi_label`.

Replace these with recorded responses once keys are available.

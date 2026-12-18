-- Applied at startup; every statement is idempotent.
CREATE EXTENSION IF NOT EXISTS postgis;

-- Generated reports, cached for 7 days. One row per address.
CREATE TABLE IF NOT EXISTS report (
    id           text PRIMARY KEY,
    bag_id       text        NOT NULL UNIQUE,
    json         jsonb       NOT NULL,
    generated_at timestamptz NOT NULL,
    expires_at   timestamptz NOT NULL
);

CREATE INDEX IF NOT EXISTS report_expires_at_idx ON report (expires_at);

-- Layer data loaded by the import job (`./gradlew importLayers`). Each import replaces its tables in one transaction.
-- Leefbaarometer 3.0 (BZK, CC0): buurt polygons in RD (EPSG:28992) with the 2020 score, and the municipality score.
CREATE TABLE IF NOT EXISTS liveability_buurt (
    code              text PRIMARY KEY,
    name              text,
    municipality_code text             NOT NULL,
    score             double precision NOT NULL,
    geom              geometry(MultiPolygon, 28992) NOT NULL
);

CREATE INDEX IF NOT EXISTS liveability_buurt_geom_idx ON liveability_buurt USING gist (geom);

CREATE TABLE IF NOT EXISTS liveability_municipality (
    code  text PRIMARY KEY,
    name  text,
    score double precision NOT NULL
);

-- What each import loaded and when, so a report can say how old a layer is.
CREATE TABLE IF NOT EXISTS layer_import (
    layer       text PRIMARY KEY,
    source      text        NOT NULL,
    as_of       date        NOT NULL,
    row_count   integer     NOT NULL,
    imported_at timestamptz NOT NULL
);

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

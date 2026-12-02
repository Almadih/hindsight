-- Apply remotely: npx wrangler d1 execute DB --remote --file migrations/0004_app_checks.sql
-- Anonymous daily active app count: one row per day, platform and visitor, filled by GET /api/app-config.
-- visitor is sha256(STATS_SALT secret + day + IP); the IP itself is never stored, and the daily salt change makes days unlinkable.
CREATE TABLE IF NOT EXISTS app_checks (
    day TEXT NOT NULL,                   -- YYYY-MM-DD, UTC
    platform TEXT NOT NULL,              -- android | ios
    visitor TEXT NOT NULL,
    version TEXT,                        -- app version (X.Y.Z), NULL for builds older than 1.1.2
    PRIMARY KEY (day, platform, visitor)
);

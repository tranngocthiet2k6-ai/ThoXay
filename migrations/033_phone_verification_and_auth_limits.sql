ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_verified BOOLEAN NOT NULL DEFAULT FALSE;
CREATE TABLE IF NOT EXISTS auth_rate_buckets (
 id VARCHAR(80) PRIMARY KEY, window_start TIMESTAMPTZ NOT NULL, attempts INTEGER NOT NULL DEFAULT 0
);
INSERT INTO auth_rate_buckets(id,window_start,attempts) VALUES ('guard',CURRENT_TIMESTAMP,0) ON CONFLICT DO NOTHING;
CREATE TABLE IF NOT EXISTS phone_verifications (
 id UUID PRIMARY KEY,phone_number VARCHAR(15) NOT NULL,purpose VARCHAR(30) NOT NULL,
 user_id BIGINT,created_at TIMESTAMPTZ NOT NULL,firebase_uid VARCHAR(128),token_hash VARCHAR(64) UNIQUE,expires_at TIMESTAMPTZ NOT NULL,
 attempts INTEGER NOT NULL DEFAULT 0,verified_at TIMESTAMPTZ,consumed_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_phone_verifications_expiry ON phone_verifications(expires_at);

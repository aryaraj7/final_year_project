-- ============================================================
-- MUSE Database Schema  (PostgreSQL / Supabase)
-- Run this in the Supabase SQL Editor to set up all tables.
-- ============================================================

-- Enable UUID generation
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ── Users ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT        NOT NULL,
    email           TEXT        NOT NULL UNIQUE,
    password_hash   TEXT        NOT NULL,
    role            TEXT        NOT NULL CHECK (role IN ('scanner', 'evaluator', 'manager')),
    subject_code    TEXT,
    is_active       BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_users_email  ON users (email);
CREATE INDEX IF NOT EXISTS idx_users_role   ON users (role);

-- ── Subjects ─────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS subjects (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code            TEXT        NOT NULL UNIQUE,
    name            TEXT        NOT NULL,
    max_marks       INTEGER     NOT NULL DEFAULT 100,
    question_count  INTEGER     NOT NULL DEFAULT 10,
    -- Per-subject answer key: [{"q": 1, "answer": "…", "marks": 5}, …]
    answer_key      JSONB       NOT NULL DEFAULT '[]',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Migration for existing databases (safe to re-run):
-- ALTER TABLE subjects ADD COLUMN IF NOT EXISTS answer_key JSONB NOT NULL DEFAULT '[]';

-- ── Scripts ──────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS scripts (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    masking_id      UUID        NOT NULL UNIQUE DEFAULT gen_random_uuid(),
    barcode_id      TEXT        NOT NULL UNIQUE,
    subject_code    TEXT        NOT NULL REFERENCES subjects (code),
    subject_name    TEXT,
    status          TEXT        NOT NULL DEFAULT 'unassigned'
                    CHECK (status IN ('unassigned', 'assigned', 'evaluated')),
    identity_path   TEXT        NOT NULL,
    content_path    TEXT        NOT NULL,
    evaluator_id    UUID        REFERENCES users (id),
    question_marks  JSONB       DEFAULT '[]',
    total_marks     INTEGER,
    uploaded_by     UUID        NOT NULL REFERENCES users (id),
    uploaded_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    assigned_at     TIMESTAMPTZ,
    evaluated_at    TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_scripts_status        ON scripts (status);
CREATE INDEX IF NOT EXISTS idx_scripts_subject_code  ON scripts (subject_code);
CREATE INDEX IF NOT EXISTS idx_scripts_evaluator_id  ON scripts (evaluator_id);
CREATE INDEX IF NOT EXISTS idx_scripts_uploaded_by   ON scripts (uploaded_by);

-- ── Audit Logs ───────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS audit_logs (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    action      TEXT        NOT NULL,
    user_id     UUID        REFERENCES users (id),
    details     TEXT,
    timestamp   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audit_timestamp ON audit_logs (timestamp DESC);

-- ============================================================
-- Row-Level Security (RLS) – enable & configure per Supabase
-- ============================================================

ALTER TABLE users       ENABLE ROW LEVEL SECURITY;
ALTER TABLE subjects    ENABLE ROW LEVEL SECURITY;
ALTER TABLE scripts     ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs  ENABLE ROW LEVEL SECURITY;

-- Service role has full access (used by the Flask backend)
CREATE POLICY "service_role_all" ON users
    FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "service_role_all" ON subjects
    FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "service_role_all" ON scripts
    FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "service_role_all" ON audit_logs
    FOR ALL USING (auth.role() = 'service_role');

-- ============================================================
-- Storage bucket setup (run via Supabase dashboard or API)
-- Bucket name: scripts
-- Access: private
-- Sub-folders are created automatically on first upload:
--   scripts/identity/<masking_id>_identity.enc
--   scripts/content/<masking_id>_content.enc
-- ============================================================

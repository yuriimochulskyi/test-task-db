-- ============================================================
-- Schema DDL - Partitioned Transactions Table
-- ============================================================
-- Table: transactions (logical name T1 from task)
-- Partitioning: BY RANGE (created_at) - monthly partitions
-- ============================================================

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "pgcrypto";  -- for gen_random_uuid() if needed

-- Main partitioned table
CREATE TABLE transactions (
    id              BIGSERIAL,
    created_at      TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    amount          NUMERIC(18, 2) NOT NULL,
    status          SMALLINT NOT NULL DEFAULT 0,  -- 0 = pending, 1 = processed
    operation_uid   UUID NOT NULL DEFAULT gen_random_uuid(),
    details         JSONB NOT NULL,
    
    -- Primary key must include partition key
    CONSTRAINT pk_transactions PRIMARY KEY (created_at, id)
) PARTITION BY RANGE (created_at);

-- Comments for documentation
COMMENT ON TABLE transactions IS 'Main transactions table (T1) with monthly partitioning';
COMMENT ON COLUMN transactions.id IS 'Auto-generated transaction ID';
COMMENT ON COLUMN transactions.created_at IS 'Transaction creation timestamp';
COMMENT ON COLUMN transactions.amount IS 'Transaction amount';
COMMENT ON COLUMN transactions.status IS '0=pending, 1=processed';
COMMENT ON COLUMN transactions.operation_uid IS 'Unique operation GUID';
COMMENT ON COLUMN transactions.details IS 'JSONB: {account_number, client_id, operation_type}';

-- ============================================================
-- Uniqueness constraint on operation_uid
-- (must include partition key in partitioned tables)
-- ============================================================
ALTER TABLE transactions 
    ADD CONSTRAINT uq_transactions_operation_uid 
    UNIQUE (operation_uid, created_at);

-- ============================================================
-- Partitions: October 2025 - January 2026 (4 months)
-- ============================================================
CREATE TABLE transactions_2025_10 PARTITION OF transactions
    FOR VALUES FROM ('2025-10-01') TO ('2025-11-01');

CREATE TABLE transactions_2025_11 PARTITION OF transactions
    FOR VALUES FROM ('2025-11-01') TO ('2025-12-01');

CREATE TABLE transactions_2025_12 PARTITION OF transactions
    FOR VALUES FROM ('2025-12-01') TO ('2026-01-01');

CREATE TABLE transactions_2026_01 PARTITION OF transactions
    FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');

-- Default partition for future data
CREATE TABLE transactions_default PARTITION OF transactions DEFAULT;

-- ============================================================
-- Indexes for performance
-- ============================================================
CREATE INDEX idx_transactions_status ON transactions (status);
CREATE INDEX idx_transactions_status_id ON transactions (status, id) WHERE status = 0;
CREATE INDEX idx_transactions_details_client ON transactions USING GIN ((details -> 'client_id'));
CREATE INDEX idx_transactions_details_type ON transactions ((details ->> 'operation_type'));

-- ============================================================
-- Real-time Aggregation with Triggers
-- ============================================================

-- Summary table (acts as materialized view with real-time updates)
CREATE TABLE client_amount_summary (
    client_id       INT NOT NULL,
    operation_type  VARCHAR(10) NOT NULL,
    total_amount    NUMERIC(18, 2) NOT NULL DEFAULT 0,
    transaction_count BIGINT NOT NULL DEFAULT 0,
    updated_at      TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    
    CONSTRAINT pk_client_amount_summary PRIMARY KEY (client_id, operation_type)
);

CREATE INDEX idx_client_summary_amount ON client_amount_summary (total_amount DESC);
CREATE INDEX idx_client_summary_updated ON client_amount_summary (updated_at);

COMMENT ON TABLE client_amount_summary IS 'Real-time aggregation of processed transactions by client and operation type';

-- ============================================================
-- Trigger function: Update summary on status change 0 → 1
-- ============================================================
CREATE OR REPLACE FUNCTION fn_trg_update_client_summary()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_client_id INT;
    v_op_type   TEXT;
BEGIN
    -- Only proceed if status changed from 0 to 1
    IF OLD.status = 0 AND NEW.status = 1 THEN
        -- Extract client info from JSONB
        v_client_id := (NEW.details ->> 'client_id')::INT;
        v_op_type := NEW.details ->> 'operation_type';
        
        -- Upsert into summary table
        INSERT INTO client_amount_summary (
            client_id, 
            operation_type, 
            total_amount, 
            transaction_count,
            updated_at
        )
        VALUES (
            v_client_id, 
            v_op_type, 
            NEW.amount, 
            1,
            NOW()
        )
        ON CONFLICT (client_id, operation_type)
        DO UPDATE SET 
            total_amount = client_amount_summary.total_amount + EXCLUDED.total_amount,
            transaction_count = client_amount_summary.transaction_count + 1,
            updated_at = NOW();
    END IF;
    
    RETURN NEW;
END;
$$;

-- ============================================================
-- Create trigger on partitioned table
-- ============================================================
CREATE TRIGGER trg_update_client_summary
    AFTER UPDATE ON transactions
    FOR EACH ROW
    WHEN (OLD.status = 0 AND NEW.status = 1)
    EXECUTE FUNCTION fn_trg_update_client_summary();

-- ============================================================
-- Utility: Initialize summary from existing data
-- ============================================================
CREATE OR REPLACE PROCEDURE sp_initialize_client_summary()
LANGUAGE plpgsql
AS $$
BEGIN
    -- Clear existing data
    TRUNCATE TABLE client_amount_summary;
    
    -- Populate from transactions
    INSERT INTO client_amount_summary (client_id, operation_type, total_amount, transaction_count, updated_at)
    SELECT 
        (details ->> 'client_id')::INT,
        details ->> 'operation_type',
        SUM(amount),
        COUNT(*),
        NOW()
    FROM transactions
    WHERE status = 1
    GROUP BY 
        (details ->> 'client_id')::INT,
        details ->> 'operation_type';
        
    RAISE NOTICE 'Initialized client_amount_summary with % rows', 
        (SELECT COUNT(*) FROM client_amount_summary);
END;
$$;

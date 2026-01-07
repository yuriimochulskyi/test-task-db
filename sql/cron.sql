-- ============================================================
-- Scheduled Jobs (pg_cron)
-- ============================================================

-- Prerequisite: pg_cron extension
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- ============================================================
-- Job 1: Insert new transaction
-- ============================================================
CREATE OR REPLACE FUNCTION fn_job_insert_pending_transaction()
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO transactions (created_at, amount, status, operation_uid, details)
    VALUES (
        NOW(),
        ROUND((random() * 9990 + 10)::NUMERIC, 2),
        0,  -- status = 0 (pending)
        gen_random_uuid(),
        jsonb_build_object(
            'account_number', 'UA' || LPAD((random() * 999999999999)::BIGINT::TEXT, 12, '0'),
            'client_id', (random() * 999 + 1)::INT,
            'operation_type', CASE WHEN random() < 0.7 THEN 'online' ELSE 'offline' END
        )
    );
END;
$$;

-- Wrapper to run every 5 seconds (12 times per minute)
CREATE OR REPLACE PROCEDURE sp_job_insert_loop()
LANGUAGE plpgsql
AS $$
BEGIN
    FOR i IN 1..12 LOOP
        PERFORM fn_job_insert_pending_transaction();
        COMMIT; -- Make data visible immediately
        PERFORM pg_sleep(5);
    END LOOP;
END;
$$;

SELECT cron.schedule(
    'job_insert_transaction',
    '* * * * *',  -- runs every minute
    $$CALL sp_job_insert_loop()$$
);

-- ============================================================
-- Job 2: Process pending transactions (Even/Odd Logic)
-- ============================================================
CREATE OR REPLACE PROCEDURE sp_job_process_loop()
LANGUAGE plpgsql
AS $$
DECLARE
    v_sec INT;
BEGIN
    -- Run 20 times per minute (every 3 seconds)
    FOR i IN 1..20 LOOP
        v_sec := EXTRACT(SECOND FROM clock_timestamp())::INT;
        
        -- Update based on parity match (even sec -> even id, odd sec -> odd id)
        UPDATE transactions
        SET status = 1
        WHERE status = 0 
          AND (id % 2) = (v_sec % 2)
          AND id IN (SELECT id FROM transactions WHERE status = 0 LIMIT 100); -- Optimize performance
          
        COMMIT;
        PERFORM pg_sleep(3);
    END LOOP;
END;
$$;

SELECT cron.schedule(
    'job_process_transactions',
    '* * * * *',
    $$CALL sp_job_process_loop()$$
);
-- ============================================================
-- Data Generation Procedure
-- ============================================================

CREATE OR REPLACE PROCEDURE sp_generate_test_data(
    p_start_date    DATE,
    p_end_date      DATE,
    p_total_rows    INT DEFAULT 100000,
    p_batch_size    INT DEFAULT 1000
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_current_batch INT := 0;
    v_rows_inserted INT := 0;
    v_date_range    INTERVAL;
BEGIN
    v_date_range := (p_end_date - p_start_date) * INTERVAL '1 day';
    
    RAISE NOTICE 'Starting data generation: % rows from % to %', 
        p_total_rows, p_start_date, p_end_date;
    
    -- Generate data in batches
    WHILE v_rows_inserted < p_total_rows LOOP
        v_current_batch := LEAST(p_batch_size, p_total_rows - v_rows_inserted);
        
        INSERT INTO transactions (created_at, amount, status, operation_uid, details)
        SELECT
            -- Random timestamp within date range
            p_start_date + (random() * v_date_range),
            -- Random amount: 10.00 - 50000.00
            ROUND((random() * 49990 + 10)::NUMERIC, 2),
            -- Status: 70% processed (1), 30% pending (0)
            CASE WHEN random() < 0.7 THEN 1 ELSE 0 END,
            -- Unique UUID
            gen_random_uuid(),
            -- JSONB details
            jsonb_build_object(
                'account_number', 'UA' || LPAD((random() * 999999999999)::BIGINT::TEXT, 12, '0'),
                'client_id', (random() * 999 + 1)::INT,
                'operation_type', CASE WHEN random() < 0.7 THEN 'online' ELSE 'offline' END
            )
        FROM generate_series(1, v_current_batch);
        
        v_rows_inserted := v_rows_inserted + v_current_batch;
        
        -- Progress notification every 10000 rows
        IF v_rows_inserted % 10000 = 0 THEN
            RAISE NOTICE 'Inserted % / % rows...', v_rows_inserted, p_total_rows;
        END IF;
        
        -- Commit batch to avoid memory issues
        COMMIT;
    END LOOP;
    
    RAISE NOTICE 'Data generation complete: % rows inserted', v_rows_inserted;
END;
$$;

-- ============================================================
-- Function for single row insertion (for scheduler)
-- ============================================================
CREATE OR REPLACE FUNCTION fn_insert_transaction(
    p_amount        NUMERIC DEFAULT NULL,
    p_client_id     INT DEFAULT NULL,
    p_operation_type TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
AS $$
DECLARE
    v_uid UUID := gen_random_uuid();
    v_amount NUMERIC(18,2);
    v_client_id INT;
    v_op_type TEXT;
BEGIN
    -- Use provided values or generate random
    v_amount := COALESCE(p_amount, ROUND((random() * 9990 + 10)::NUMERIC, 2));
    v_client_id := COALESCE(p_client_id, (random() * 999 + 1)::INT);
    v_op_type := COALESCE(p_operation_type, 
        CASE WHEN random() < 0.7 THEN 'online' ELSE 'offline' END);
    
    INSERT INTO transactions (created_at, amount, status, operation_uid, details)
    VALUES (
        NOW(),
        v_amount,
        0,  -- Always pending for scheduler
        v_uid,
        jsonb_build_object(
            'account_number', 'UA' || LPAD((random() * 999999999999)::BIGINT::TEXT, 12, '0'),
            'client_id', v_client_id,
            'operation_type', v_op_type
        )
    );
    
    RETURN v_uid;
END;
$$;

-- ============================================================
-- Seed Initial Data
-- ============================================================

-- Generate 100,000 rows for Oct 2025 - Jan 2026
CALL sp_generate_test_data('2025-10-01'::DATE, '2026-01-31'::DATE, 100000);

-- Initialize summary table
CALL sp_initialize_client_summary();

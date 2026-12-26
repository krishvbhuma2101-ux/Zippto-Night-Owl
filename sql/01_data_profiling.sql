
-- QUERY 1: Row counts across all tables

SELECT 'orders' AS table_name, COUNT(*) AS row_count
FROM raw_orders

UNION ALL

SELECT 'customers', COUNT(*) FROM raw_customers

UNION ALL

SELECT 'stores', COUNT(*) FROM raw_stores

UNION ALL

SELECT 'riders', COUNT(*) FROM raw_riders

UNION ALL

SELECT 'experiment_assignment', COUNT(*) FROM raw_experiment_assignment

UNION ALL

SELECT 'cost_rider_by_hour', COUNT(*) FROM raw_cost_rider_by_hour;


-- QUERY 2: Inspect the orders table structure

DESCRIBE raw_orders;


-- QUERY 3: Distribution of order statuses

SELECT
    status,
    COUNT(*) AS row_count
FROM raw_orders
GROUP BY status
ORDER BY row_count DESC;


-- QUERY 4: City name variations

SELECT
    city,
    COUNT(*) AS row_count
FROM raw_orders
GROUP BY city
ORDER BY city;


-- QUERY 5: Source system distribution

SELECT
    source_system,
    COUNT(*) AS row_count
FROM raw_orders
GROUP BY source_system
ORDER BY row_count DESC;

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT order_id) AS unique_orders
FROM cleaned_orders;

SELECT COUNT(*) AS test_orders
FROM cleaned_orders
WHERE is_test = TRUE;

SELECT city, COUNT(*) AS orders
FROM cleaned_orders
GROUP BY city
ORDER BY city;

SELECT
    COUNT(*) AS total_refunds,
    COUNT(DISTINCT refund_id) AS unique_refunds
FROM cleaned_refunds;

WITH delivered AS (
    SELECT
        order_id,
        COUNT(*) AS occurrences,
        MAX(
            CASE
                WHEN lower(trim(is_test)) IN ('true', '1', 'yes')
                THEN 1 ELSE 0
            END
        ) AS is_test
    FROM raw_orders
    WHERE status = 'DELIVERED'
    GROUP BY order_id
)
SELECT
    SUM(occurrences) AS raw_delivered_rows,
    COUNT(*) AS distinct_delivered_orders,
    SUM(occurrences - 1) AS duplicate_rows_removed,
    COUNT(*) FILTER (WHERE is_test = 1) AS unique_test_orders,
    COUNT(*) FILTER (WHERE is_test = 0) AS final_clean_orders
FROM delivered;
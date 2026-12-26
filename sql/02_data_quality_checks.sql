
-- QUERY 1: Check duplicate order IDs
SELECT
    COUNT(*) AS duplicated_order_ids,
    SUM(order_count - 1) AS excess_duplicate_rows
FROM (
    SELECT order_id, COUNT(*) AS order_count
    FROM raw_orders
    GROUP BY order_id
    HAVING COUNT(*) > 1
);


-- QUERY 2: Inspect duplicate records
SELECT
    order_id,
    COUNT(*) AS occurrences
FROM raw_orders
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC
LIMIT 20;


-- QUERY 3: Identify test orders
SELECT
    is_test,
    COUNT(*) AS row_count
FROM raw_orders
GROUP BY is_test
ORDER BY row_count DESC;


-- QUERY 4: Inspect timestamp formats by source
SELECT
    source_system,
    COUNT(*) AS total_rows,
    COUNT(*) FILTER (
        WHERE regexp_matches(created_at, '.*Z$')
    ) AS utc_z_suffix,
    COUNT(*) FILTER (
        WHERE regexp_matches(created_at, '.*[+-][0-9]{2}:[0-9]{2}$')
    ) AS timezone_offset,
    COUNT(*) FILTER (
        WHERE NOT regexp_matches(
            created_at,
            '.*(Z|[+-][0-9]{2}:[0-9]{2})$'
        )
    ) AS no_timezone_suffix
FROM raw_orders
GROUP BY source_system;


-- QUERY 5: Inspect actual timestamp examples
SELECT
    source_system,
    created_at
FROM raw_orders
USING SAMPLE 5 ROWS (reservoir)
ORDER BY source_system;


-- QUERY 6: Inspect refund records
SELECT
    status,
    gmv,
    discount,
    delivery_fee,
    created_at,
    city
FROM raw_orders
WHERE status = 'REFUNDED'
LIMIT 20;


-- QUERY 7: Check missing or blank important values
SELECT
    COUNT(*) FILTER (
        WHERE order_id IS NULL OR TRIM(order_id) = ''
    ) AS missing_order_id,

    COUNT(*) FILTER (
        WHERE customer_id IS NULL OR TRIM(customer_id) = ''
    ) AS missing_customer_id,

    COUNT(*) FILTER (
        WHERE created_at IS NULL OR TRIM(created_at) = ''
    ) AS missing_created_at,

    COUNT(*) FILTER (
        WHERE gmv IS NULL OR TRIM(gmv) = ''
    ) AS missing_gmv,

    COUNT(*) FILTER (
        WHERE delivered_minutes IS NULL
           OR TRIM(delivered_minutes) = ''
    ) AS missing_delivery_minutes

FROM raw_orders;


-- QUERY 8: Check whether duplicate IDs have conflicting data

SELECT
    order_id,
    COUNT(*) AS occurrences,
    COUNT(DISTINCT status) AS different_statuses,
    COUNT(DISTINCT gmv) AS different_gmv_values,
    COUNT(DISTINCT customer_id) AS different_customers,
    COUNT(DISTINCT created_at) AS different_timestamps
FROM raw_orders
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY different_statuses DESC, order_id
LIMIT 30;


-- QUERY 9: Missing delivery duration by order status

SELECT
    status,
    COUNT(*) AS total_rows,
    COUNT(*) FILTER (
        WHERE delivered_minutes IS NULL
           OR TRIM(delivered_minutes) = ''
    ) AS missing_delivery_minutes
FROM raw_orders
GROUP BY status
ORDER BY status;


-- QUERY 10: Test orders by status

SELECT
    is_test,
    status,
    COUNT(*) AS row_count
FROM raw_orders
GROUP BY is_test, status
ORDER BY is_test, status;


-- QUERY 11: Check city names with leading/trailing spaces

SELECT
    city,
    TRIM(city) AS trimmed_city,
    COUNT(*) AS row_count
FROM raw_orders
GROUP BY city, TRIM(city)
HAVING city <> TRIM(city)
ORDER BY row_count DESC;


-- QUERY 12: Refund records by source system

SELECT
    source_system,
    COUNT(*) AS refund_rows,
    SUM(TRY_CAST(gmv AS DOUBLE)) AS total_refunded_gmv
FROM raw_orders
WHERE status = 'REFUNDED'
GROUP BY source_system;


-- Check all duplicated IDs for conflicting attributes

WITH duplicate_ids AS (
    SELECT order_id
    FROM raw_orders
    GROUP BY order_id
    HAVING COUNT(*) > 1
),

duplicate_analysis AS (
    SELECT
        o.order_id,
        COUNT(*) AS occurrences,
        COUNT(DISTINCT o.status) AS status_variants,
        COUNT(DISTINCT o.gmv) AS gmv_variants,
        COUNT(DISTINCT o.customer_id) AS customer_variants,
        COUNT(DISTINCT o.created_at) AS timestamp_variants,
        COUNT(DISTINCT o.store_id) AS store_variants,
        COUNT(DISTINCT o.rider_id) AS rider_variants
    FROM raw_orders o
    INNER JOIN duplicate_ids d
        ON o.order_id = d.order_id
    GROUP BY o.order_id
)

SELECT
    COUNT(*) AS duplicate_ids,

    SUM(CASE WHEN status_variants > 1
        THEN 1 ELSE 0 END) AS conflicting_status,

    SUM(CASE WHEN gmv_variants > 1
        THEN 1 ELSE 0 END) AS conflicting_gmv,

    SUM(CASE WHEN customer_variants > 1
        THEN 1 ELSE 0 END) AS conflicting_customer,

    SUM(CASE WHEN timestamp_variants > 1
        THEN 1 ELSE 0 END) AS different_timestamps,

    SUM(CASE WHEN store_variants > 1
        THEN 1 ELSE 0 END) AS conflicting_store,

    SUM(CASE WHEN rider_variants > 1
        THEN 1 ELSE 0 END) AS conflicting_rider

FROM duplicate_analysis;

WITH duplicate_ids AS (
    SELECT order_id
    FROM raw_orders
    GROUP BY order_id
    HAVING COUNT(*) > 1
)

SELECT
    COUNT(*) FILTER (
        WHERE different_values > 0
    ) AS ids_with_other_conflicts
FROM (
    SELECT
        o.order_id,
        COUNT(DISTINCT CONCAT_WS('|',
            o.city,
            o.source_system,
            o.discount,
            o.delivery_fee,
            o.promo_code,
            o.promised_minutes,
            o.delivered_minutes,
            o.is_test
        )) AS different_values
    FROM raw_orders o
    JOIN duplicate_ids d USING (order_id)
    GROUP BY o.order_id
);

SELECT
    order_id,
    COUNT(*) AS row_count,
    STRING_AGG(DISTINCT city, ', ') AS cities,
    STRING_AGG(DISTINCT source_system, ', ') AS sources,
    STRING_AGG(DISTINCT discount, ', ') AS discounts,
    STRING_AGG(DISTINCT delivery_fee, ', ') AS delivery_fees,
    STRING_AGG(DISTINCT promo_code, ', ') AS promo_codes,
    STRING_AGG(DISTINCT promised_minutes, ', ') AS promised_values,
    STRING_AGG(DISTINCT delivered_minutes, ', ') AS delivered_values,
    STRING_AGG(DISTINCT is_test, ', ') AS test_values
FROM raw_orders
WHERE order_id IN (
    SELECT order_id
    FROM raw_orders
    GROUP BY order_id
    HAVING COUNT(*) > 1
)
GROUP BY order_id
HAVING
    COUNT(DISTINCT (
        city, source_system, discount, delivery_fee,
        promo_code, promised_minutes, delivered_minutes, is_test
    )) > 1
LIMIT 20;

WITH duplicate_ids AS (
    SELECT order_id
    FROM raw_orders
    GROUP BY order_id
    HAVING COUNT(*) > 1
),
variations AS (
    SELECT
        o.order_id,
        COUNT(DISTINCT city) AS cities,
        COUNT(DISTINCT source_system) AS sources,
        COUNT(DISTINCT discount) AS discounts,
        COUNT(DISTINCT delivery_fee) AS fees,
        COUNT(DISTINCT promo_code) AS promos,
        COUNT(DISTINCT promised_minutes) AS promised,
        COUNT(DISTINCT delivered_minutes) AS delivered,
        COUNT(DISTINCT is_test) AS test_flags
    FROM raw_orders o
    JOIN duplicate_ids d USING (order_id)
    GROUP BY o.order_id
)
SELECT
    COUNT(*) AS duplicate_ids,
    COUNT(*) FILTER (WHERE cities > 1) AS city_variations,
    COUNT(*) FILTER (WHERE sources > 1) AS source_variations,
    COUNT(*) FILTER (WHERE discounts > 1) AS discount_conflicts,
    COUNT(*) FILTER (WHERE fees > 1) AS fee_conflicts,
    COUNT(*) FILTER (WHERE promos > 1) AS promo_conflicts,
    COUNT(*) FILTER (WHERE promised > 1) AS promised_time_conflicts,
    COUNT(*) FILTER (WHERE delivered > 1) AS delivered_time_conflicts,
    COUNT(*) FILTER (WHERE test_flags > 1) AS test_flag_conflicts
FROM variations;

SELECT
    source_system,
    COUNT(*) AS rows,
    COUNT(*) FILTER (
        WHERE created_at LIKE '%Z'
    ) AS utc_z_timestamps,
    COUNT(*) FILTER (
        WHERE created_at NOT LIKE '%Z'
    ) AS other_timestamps,
    MIN(created_at) AS sample_min,
    MAX(created_at) AS sample_max
FROM raw_orders
GROUP BY source_system;

WITH normalized AS (
    SELECT
        order_id,
        source_system,
        CASE
            WHEN source_system = 'legacy_pos'
                THEN CAST(
                    CAST(created_at AS TIMESTAMPTZ)
                    AT TIME ZONE 'Asia/Kolkata'
                    AS TIMESTAMP
                )
            ELSE CAST(created_at AS TIMESTAMP)
        END AS created_at_ist
    FROM raw_orders
),
duplicate_check AS (
    SELECT
        order_id,
        COUNT(DISTINCT created_at_ist) AS timestamp_versions
    FROM normalized
    GROUP BY order_id
    HAVING COUNT(*) > 1
)
SELECT
    COUNT(*) AS duplicate_ids,
    COUNT(*) FILTER (
        WHERE timestamp_versions = 1
    ) AS same_instant_after_conversion,
    COUNT(*) FILTER (
        WHERE timestamp_versions > 1
    ) AS still_different_after_conversion
FROM duplicate_check;

SELECT
    r.order_id,
    r.status AS refund_status,
    r.gmv AS refund_gmv,
    o.status AS original_status,
    o.gmv AS original_gmv,
    o.created_at AS original_timestamp,
    r.created_at AS refund_timestamp
FROM raw_orders r
LEFT JOIN raw_orders o
    ON r.order_id = o.order_id
    AND o.status = 'DELIVERED'
WHERE r.status = 'REFUNDED'
LIMIT 15;

WITH refunds AS (
    SELECT
        order_id AS refund_id,
        regexp_replace(order_id, '-R$', '') AS original_order_id,
        gmv AS refund_gmv,
        created_at AS refund_timestamp,
        source_system
    FROM raw_orders
    WHERE status = 'REFUNDED'
),
originals AS (
    SELECT
        order_id,
        city,
        created_at,
        gmv,
        status
    FROM raw_orders
    WHERE status = 'DELIVERED'
)
SELECT
    COUNT(*) AS total_refund_rows,
    COUNT(o.order_id) AS matched_refunds,
    COUNT(*) - COUNT(o.order_id) AS unmatched_refunds
FROM refunds r
LEFT JOIN originals o
    ON r.original_order_id = o.order_id;

SELECT
    r.order_id AS refund_id,
    regexp_replace(r.order_id, '-R$', '') AS original_order_id,
    r.gmv AS refund_gmv,
    o.city,
    o.created_at AS original_timestamp,
    r.created_at AS refund_timestamp
FROM raw_orders r
LEFT JOIN raw_orders o
    ON regexp_replace(r.order_id, '-R$', '') = o.order_id
    AND o.status = 'DELIVERED'
WHERE r.status = 'REFUNDED'
LIMIT 15;

SELECT
    status,
    COUNT(*) AS rows
FROM raw_orders
GROUP BY status
ORDER BY status;

WITH refunds AS (
    SELECT
        order_id,
        regexp_replace(order_id, '-R$', '') AS original_order_id
    FROM raw_orders
    WHERE status = 'REFUNDED'
),
originals AS (
    SELECT DISTINCT order_id
    FROM raw_orders
    WHERE status = 'DELIVERED'
)
SELECT
    COUNT(DISTINCT r.order_id) AS refund_rows,
    COUNT(DISTINCT r.order_id)
        FILTER (WHERE o.order_id IS NOT NULL) AS matched_refunds,
    COUNT(DISTINCT r.order_id)
        FILTER (WHERE o.order_id IS NULL) AS unmatched_refunds
FROM refunds r
LEFT JOIN originals o
    ON r.original_order_id = o.order_id;

SELECT
    order_id AS refund_id,
    COUNT(*) AS occurrences,
    COUNT(DISTINCT gmv) AS different_refund_amounts,
    COUNT(DISTINCT created_at) AS different_timestamps,
    COUNT(DISTINCT source_system) AS different_sources
FROM raw_orders
WHERE status = 'REFUNDED'
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC
LIMIT 20;

WITH normalized_refunds AS (
    SELECT
        order_id,
        gmv,
        source_system,
        CASE
            WHEN source_system = 'legacy_pos'
                THEN CAST(
                    CAST(created_at AS TIMESTAMPTZ)
                    AT TIME ZONE 'Asia/Kolkata'
                    AS TIMESTAMP
                )
            ELSE CAST(created_at AS TIMESTAMP)
        END AS refund_timestamp_ist
    FROM raw_orders
    WHERE status = 'REFUNDED'
),
duplicate_refunds AS (
    SELECT
        order_id,
        COUNT(*) AS occurrences,
        COUNT(DISTINCT gmv) AS amount_versions,
        COUNT(DISTINCT refund_timestamp_ist) AS timestamp_versions,
        COUNT(DISTINCT source_system) AS source_versions
    FROM normalized_refunds
    GROUP BY order_id
    HAVING COUNT(*) > 1
)
SELECT
    COUNT(*) AS duplicate_refund_ids,
    SUM(occurrences - 1) AS extra_rows,
    COUNT(*) FILTER (WHERE amount_versions > 1) AS amount_conflicts,
    COUNT(*) FILTER (WHERE timestamp_versions > 1) AS timestamp_conflicts,
    COUNT(*) FILTER (WHERE source_versions > 1) AS source_variations
FROM duplicate_refunds;
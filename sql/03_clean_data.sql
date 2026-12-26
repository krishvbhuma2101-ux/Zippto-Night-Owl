-- =========================================================
-- ZIPPTO NIGHT OWL
-- 03_clean_data.sql
-- =========================================================


-- 1. CLEANED DELIVERED ORDERS
-- Normalize timestamps and cities, deduplicate, exclude tests.

CREATE OR REPLACE TABLE cleaned_orders AS

WITH normalized AS (
    SELECT
        order_id,
        customer_id,
        store_id,
        rider_id,

        CASE
            WHEN lower(trim(city)) IN ('blr', 'bangalore', 'bengaluru')
                THEN 'Bengaluru'
            WHEN lower(trim(city)) IN ('hyd', 'hyderabad')
                THEN 'Hyderabad'
            WHEN lower(trim(city)) IN ('bombay', 'mumbai')
                THEN 'Mumbai'
            WHEN lower(trim(city)) IN ('gurgaon', 'gurugram')
                THEN 'Gurugram'
            ELSE trim(city)
        END AS city,

        CASE
            WHEN source_system = 'legacy_pos'
                THEN CAST(
                    CAST(created_at AS TIMESTAMPTZ)
                    AT TIME ZONE 'Asia/Kolkata'
                    AS TIMESTAMP
                )
            ELSE CAST(created_at AS TIMESTAMP)
        END AS created_at_ist,

        source_system,
        status,
        TRY_CAST(gmv AS DOUBLE) AS gmv,
        TRY_CAST(discount AS DOUBLE) AS discount,
        TRY_CAST(delivery_fee AS DOUBLE) AS delivery_fee,
        promo_code,
        TRY_CAST(promised_minutes AS INTEGER) AS promised_minutes,
        TRY_CAST(delivered_minutes AS INTEGER) AS delivered_minutes,

        CASE
            WHEN lower(trim(is_test)) IN ('true', '1', 'yes')
                THEN TRUE
            ELSE FALSE
        END AS is_test,

        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY
                CASE WHEN source_system = 'app' THEN 0 ELSE 1 END,
                created_at
        ) AS row_num

    FROM raw_orders
    WHERE status = 'DELIVERED'
)

SELECT
    order_id,
    customer_id,
    store_id,
    rider_id,
    city,
    created_at_ist,
    source_system,
    status,
    gmv,
    discount,
    delivery_fee,
    promo_code,
    promised_minutes,
    delivered_minutes,
    is_test

FROM normalized
WHERE row_num = 1
  AND is_test = FALSE;


-- 2. CLEANED REFUNDS
-- Deduplicate refund IDs and link to original delivered orders.
-- Refund city and timestamp attribution comes from the original order.

CREATE OR REPLACE TABLE cleaned_refunds AS

WITH normalized_refunds AS (
    SELECT
        order_id AS refund_id,

        regexp_replace(order_id, '-R$', '') AS original_order_id,

        CASE
            WHEN source_system = 'legacy_pos'
                THEN CAST(
                    CAST(created_at AS TIMESTAMPTZ)
                    AT TIME ZONE 'Asia/Kolkata'
                    AS TIMESTAMP
                )
            ELSE CAST(created_at AS TIMESTAMP)
        END AS refund_timestamp_ist,

        source_system,
        TRY_CAST(gmv AS DOUBLE) AS refund_gmv,

        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY
                CASE WHEN source_system = 'app' THEN 0 ELSE 1 END,
                created_at
        ) AS row_num

    FROM raw_orders
    WHERE status = 'REFUNDED'
),

deduplicated_refunds AS (
    SELECT
        refund_id,
        original_order_id,
        refund_timestamp_ist,
        source_system,
        refund_gmv
    FROM normalized_refunds
    WHERE row_num = 1
)

SELECT
    r.refund_id,
    r.original_order_id,
    o.customer_id,
    o.city,
    o.created_at_ist AS original_order_timestamp_ist,
    r.refund_timestamp_ist,
    r.source_system,
    r.refund_gmv

FROM deduplicated_refunds r

INNER JOIN cleaned_orders o
    ON r.original_order_id = o.order_id;


-- 3. ORDER-LEVEL FINANCIAL TABLE
-- Attach refunds to their original delivered orders.

CREATE OR REPLACE TABLE cleaned_order_financials AS

WITH refund_totals AS (
    SELECT
        original_order_id,
        SUM(refund_gmv) AS refunded_gmv
    FROM cleaned_refunds
    GROUP BY original_order_id
)

SELECT
    o.*,

    COALESCE(r.refunded_gmv, 0) AS refunded_gmv,

    o.gmv + COALESCE(r.refunded_gmv, 0) AS net_gmv

FROM cleaned_orders o

LEFT JOIN refund_totals r
    ON o.order_id = r.original_order_id;
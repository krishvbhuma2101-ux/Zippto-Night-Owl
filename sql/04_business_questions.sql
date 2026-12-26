-- ============================================================
-- Q1. COUNT OF DELIVERED ORDERS AFTER CLEANING
-- ============================================================

SELECT
    COUNT(*) AS cleaned_delivered_orders
FROM cleaned_orders;

-- ============================================================
-- Q2. NET GMV BY CITY SINCE LAUNCH
-- ============================================================

SELECT
    city,
    ROUND(SUM(net_gmv), 2) AS net_gmv,
    RANK() OVER (ORDER BY SUM(net_gmv) DESC) AS city_rank
FROM cleaned_order_financials
WHERE created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
GROUP BY city
ORDER BY net_gmv DESC;

-- ============================================================
-- Q3. SHARE OF NIGHT ORDERS SINCE LAUNCH
-- ============================================================

SELECT
    COUNT(*) AS total_orders,

    COUNT(*) FILTER (
        WHERE EXTRACT(HOUR FROM created_at_ist) < 4
    ) AS night_orders,

    COUNT(*) FILTER (
        WHERE EXTRACT(HOUR FROM created_at_ist) >= 4
    ) AS day_orders,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE EXTRACT(HOUR FROM created_at_ist) < 4
        ) / COUNT(*),
        2
    ) AS night_order_share_pct

FROM cleaned_orders
WHERE created_at_ist >= TIMESTAMP '2026-09-28 00:00:00';

-- ============================================================
-- Q4. AOV - NIGHT VS DAY SINCE LAUNCH
-- ============================================================

SELECT
    CASE
        WHEN EXTRACT(HOUR FROM created_at_ist) < 4 THEN 'Night'
        ELSE 'Day'
    END AS hour_band,

    COUNT(*) AS total_orders,

    ROUND(SUM(gmv), 2) AS total_gmv,

    ROUND(AVG(gmv), 2) AS aov

FROM cleaned_orders
WHERE created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
GROUP BY hour_band
ORDER BY
    CASE WHEN hour_band = 'Night' THEN 1 ELSE 2 END;

-- ============================================================
-- Q5. ON-TIME DELIVERY % - NIGHT VS DAY
-- ============================================================

SELECT
    CASE
        WHEN EXTRACT(HOUR FROM created_at_ist) < 4 THEN 'Night'
        ELSE 'Day'
    END AS hour_band,

    COUNT(*) AS total_orders,

    COUNT(*) FILTER (
        WHERE delivered_minutes <= promised_minutes
    ) AS on_time_orders,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE delivered_minutes <= promised_minutes
        ) / COUNT(*),
        2
    ) AS on_time_pct

FROM cleaned_orders
WHERE created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
GROUP BY hour_band
ORDER BY
    CASE WHEN hour_band = 'Night' THEN 1 ELSE 2 END;

-- ============================================================
-- Q6. CONTRIBUTION MARGIN PER ORDER - NIGHT VS DAY
-- ============================================================

WITH date_spine AS (
    SELECT CAST(generate_series AS DATE) AS night_date
    FROM generate_series(
        DATE '2026-09-28',
        (
            SELECT MAX(CAST(created_at_ist AS DATE))
            FROM cleaned_order_financials
            WHERE created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
        ),
        INTERVAL 1 DAY
    )
),

enabled_store_nights AS (
    SELECT
        s.store_id,
        d.night_date
    FROM raw_stores s
    CROSS JOIN date_spine d
    WHERE lower(trim(s.night_enabled)) = 'true'
),

night_fixed_cost AS (
    SELECT
        COUNT(*) * 2300.0 AS total_night_store_cost,
        COUNT(*) AS total_store_nights
    FROM enabled_store_nights
),

order_economics AS (
    SELECT
        CASE
            WHEN EXTRACT(HOUR FROM o.created_at_ist) < 4 THEN 'Night'
            ELSE 'Day'
        END AS hour_band,

        COUNT(*) AS total_orders,

        SUM(
            0.22 * (o.net_gmv - o.discount) + o.delivery_fee
        ) AS net_revenue,

        SUM(TRY_CAST(c.rider_cost_per_order AS DOUBLE)) AS rider_cost,

        COUNT(*) * 7.0 AS packaging_cost

    FROM cleaned_order_financials o
    JOIN raw_cost_rider_by_hour c
        ON EXTRACT(HOUR FROM o.created_at_ist) = TRY_CAST(c.hour AS INTEGER)

    WHERE o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'

    GROUP BY hour_band
)

SELECT
    e.hour_band,
    e.total_orders,

    ROUND(e.net_revenue, 2) AS net_revenue,
    ROUND(e.rider_cost, 2) AS rider_cost,
    ROUND(e.packaging_cost, 2) AS packaging_cost,

    CASE
        WHEN e.hour_band = 'Night'
        THEN ROUND(f.total_night_store_cost, 2)
        ELSE 0
    END AS night_store_cost,

    ROUND(
        e.net_revenue
        - e.rider_cost
        - e.packaging_cost
        - CASE
            WHEN e.hour_band = 'Night'
            THEN f.total_night_store_cost
            ELSE 0
          END,
        2
    ) AS total_contribution_margin,

    ROUND(
        (
            e.net_revenue
            - e.rider_cost
            - e.packaging_cost
            - CASE
                WHEN e.hour_band = 'Night'
                THEN f.total_night_store_cost
                ELSE 0
              END
        ) / e.total_orders,
        2
    ) AS contribution_margin_per_order,

    f.total_store_nights

FROM order_economics e
CROSS JOIN night_fixed_cost f
ORDER BY
    CASE WHEN e.hour_band = 'Night' THEN 1 ELSE 2 END;

-- ============================================================
-- Q7. CITY WITH THE MOST NEGATIVE NIGHT CONTRIBUTION MARGIN
-- ============================================================

WITH date_spine AS (
    SELECT CAST(generate_series AS DATE) AS night_date
    FROM generate_series(
        DATE '2026-09-28',
        (
            SELECT MAX(CAST(created_at_ist AS DATE))
            FROM cleaned_order_financials
            WHERE created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
        ),
        INTERVAL 1 DAY
    )
),

enabled_store_nights AS (
    SELECT
        CASE
            WHEN lower(trim(s.city)) IN ('blr', 'bangalore', 'bengaluru') THEN 'Bengaluru'
            WHEN lower(trim(s.city)) IN ('hyd', 'hyderabad') THEN 'Hyderabad'
            WHEN lower(trim(s.city)) IN ('bombay', 'mumbai') THEN 'Mumbai'
            WHEN lower(trim(s.city)) IN ('gurgaon', 'gurugram') THEN 'Gurugram'
            ELSE trim(s.city)
        END AS city,
        d.night_date
    FROM raw_stores s
    CROSS JOIN date_spine d
    WHERE lower(trim(s.night_enabled)) = 'true'
),

city_fixed_cost AS (
    SELECT
        city,
        COUNT(*) * 2300.0 AS night_store_cost
    FROM enabled_store_nights
    GROUP BY city
),

city_night_economics AS (
    SELECT
        o.city,
        COUNT(*) AS night_orders,

        SUM(
            0.22 * (o.net_gmv - o.discount) + o.delivery_fee
        ) AS net_revenue,

        SUM(TRY_CAST(c.rider_cost_per_order AS DOUBLE)) AS rider_cost,

        COUNT(*) * 7.0 AS packaging_cost

    FROM cleaned_order_financials o
    JOIN raw_cost_rider_by_hour c
        ON EXTRACT(HOUR FROM o.created_at_ist)
           = TRY_CAST(c.hour AS INTEGER)

    WHERE o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
      AND EXTRACT(HOUR FROM o.created_at_ist) < 4

    GROUP BY o.city
)

SELECT
    e.city,
    e.night_orders,

    ROUND(e.net_revenue, 2) AS net_revenue,
    ROUND(e.rider_cost, 2) AS rider_cost,
    ROUND(e.packaging_cost, 2) AS packaging_cost,
    ROUND(f.night_store_cost, 2) AS night_store_cost,

    ROUND(
        e.net_revenue
        - e.rider_cost
        - e.packaging_cost
        - f.night_store_cost,
        2
    ) AS total_contribution_margin,

    ROUND(
        (
            e.net_revenue
            - e.rider_cost
            - e.packaging_cost
            - f.night_store_cost
        ) / e.night_orders,
        2
    ) AS contribution_margin_per_order

FROM city_night_economics e
JOIN city_fixed_cost f
    ON e.city = f.city

ORDER BY contribution_margin_per_order ASC;

-- ============================================================
-- Q8. NIGHT REPEAT RATE SINCE LAUNCH
-- ============================================================

WITH customer_night_orders AS (
    SELECT
        customer_id,
        COUNT(*) AS night_orders
    FROM cleaned_orders
    WHERE created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
      AND EXTRACT(HOUR FROM created_at_ist) < 4
    GROUP BY customer_id
)

SELECT
    COUNT(*) AS night_customers,

    COUNT(*) FILTER (
        WHERE night_orders >= 2
    ) AS repeat_night_customers,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE night_orders >= 2
        ) / COUNT(*),
        2
    ) AS night_repeat_rate_pct

FROM customer_night_orders;

-- ============================================================
-- Q9. REFUND RATE - NIGHT VS DAY SINCE LAUNCH
-- ============================================================

SELECT
    CASE
        WHEN EXTRACT(HOUR FROM o.created_at_ist) < 4 THEN 'Night'
        ELSE 'Day'
    END AS hour_band,

    ROUND(SUM(o.gmv), 2) AS original_gmv,

    ROUND(SUM(COALESCE(r.refunded_gmv, 0)), 2) AS refunded_gmv,

    ROUND(
        100.0 * ABS(SUM(COALESCE(r.refunded_gmv, 0)))
        / NULLIF(SUM(o.gmv), 0),
        2
    ) AS refund_rate_pct

FROM cleaned_order_financials o

LEFT JOIN (
    SELECT
        original_order_id,
        SUM(refund_gmv) AS refunded_gmv
    FROM cleaned_refunds
    GROUP BY original_order_id
) r
    ON o.order_id = r.original_order_id

WHERE o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'

GROUP BY hour_band

ORDER BY
    CASE WHEN hour_band = 'Night' THEN 1 ELSE 2 END;

-- ============================================================
-- Q10. DUPLICATE ROWS REMOVED DURING CLEANING
-- ============================================================

WITH delivered_duplicates AS (
    SELECT
        COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows_removed
    FROM raw_orders
    WHERE status = 'DELIVERED'
),

refund_duplicates AS (
    SELECT
        COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows_removed
    FROM raw_orders
    WHERE status = 'REFUNDED'
)

SELECT
    d.duplicate_rows_removed AS delivered_duplicate_rows_removed,
    r.duplicate_rows_removed AS refund_duplicate_rows_removed,
    d.duplicate_rows_removed + r.duplicate_rows_removed
        AS total_duplicate_rows_removed
FROM delivered_duplicates d
CROSS JOIN refund_duplicates r;

-- ============================================================
-- Q11. RAW ROWS WITH UTC TIMESTAMPS
-- ============================================================

SELECT
    COUNT(*) FILTER (
        WHERE right(trim(created_at), 1) = 'Z'
    ) AS utc_timestamp_rows,

    COUNT(*) FILTER (
        WHERE right(trim(created_at), 1) <> 'Z'
    ) AS ist_timestamp_rows,

    COUNT(*) AS total_raw_rows

FROM raw_orders;

-- ============================================================
-- Q12. EXPERIMENT: NIGHT ORDERS PER ASSIGNED USER
-- ============================================================

WITH user_night_orders AS (
    SELECT
        a.customer_id,
        a.experiment_group,
        COUNT(o.order_id) AS night_orders

    FROM raw_experiment_assignment a

    LEFT JOIN cleaned_orders o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
        AND EXTRACT(HOUR FROM o.created_at_ist) < 4

    WHERE CAST(a.assigned_at AS DATE) >= DATE '2026-09-28'

    GROUP BY
        a.customer_id,
        a.experiment_group
),

group_summary AS (
    SELECT
        experiment_group,
        COUNT(*) AS assigned_users,
        SUM(night_orders) AS total_night_orders,
        AVG(night_orders) AS night_orders_per_user
    FROM user_night_orders
    GROUP BY experiment_group
)

SELECT
    experiment_group,
    assigned_users,
    total_night_orders,

    ROUND(night_orders_per_user, 4)
        AS night_orders_per_user,

    ROUND(
        100.0 * (
            night_orders_per_user /
            NULLIF(
                (SELECT night_orders_per_user
                 FROM group_summary
                 WHERE experiment_group = 'control'),
                0
            ) - 1
        ),
        2
    ) AS lift_vs_control_pct

FROM group_summary
ORDER BY
    CASE
        WHEN experiment_group = 'control' THEN 1
        ELSE 2
    END;
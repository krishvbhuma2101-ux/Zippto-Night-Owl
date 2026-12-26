-- ==========================================
-- M5: POWER BI DASHBOARD VIEWS
-- ==========================================


-- VIEW 1: Daily business performance by city

CREATE OR REPLACE VIEW vw_daily_city_performance AS

SELECT
    CAST(created_at_ist AS DATE) AS order_date,
    city,
    COUNT(*) AS total_orders,
    SUM(gmv) AS gross_merchandise_value,
    SUM(net_gmv) AS net_gmv,
    SUM(discount) AS total_discounts,
    SUM(delivery_fee) AS delivery_fee_revenue,
    ROUND(AVG(gmv), 2) AS average_order_value,

    COUNT(*) FILTER (
        WHERE EXTRACT(HOUR FROM created_at_ist) < 4
    ) AS night_orders,

    COUNT(*) FILTER (
        WHERE EXTRACT(HOUR FROM created_at_ist) >= 4
    ) AS day_orders

FROM cleaned_order_financials
GROUP BY
    CAST(created_at_ist AS DATE),
    city;


-- ==========================================
-- VIEW 2: NIGHT OPERATIONS PERFORMANCE
-- Granularity: Date + City + Daypart
-- ==========================================

CREATE OR REPLACE VIEW vw_night_operations AS

SELECT
    CAST(o.created_at_ist AS DATE) AS order_date,

    o.city,

    CASE
        WHEN EXTRACT(HOUR FROM o.created_at_ist) < 4
        THEN 'Night'
        ELSE 'Day'
    END AS daypart,

    COUNT(*) AS total_orders,

    SUM(o.gmv) AS gross_merchandise_value,

    SUM(o.net_gmv) AS net_gmv,

    ROUND(AVG(o.gmv), 2) AS average_order_value,

    COUNT(*) FILTER (
        WHERE o.delivered_minutes <= o.promised_minutes
    ) AS on_time_orders,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE o.delivered_minutes <= o.promised_minutes
        ) / COUNT(*),
        2
    ) AS on_time_percentage,

    SUM(ABS(o.refunded_gmv)) AS refunded_gmv,

    ROUND(
        100.0 * SUM(ABS(o.refunded_gmv))
        / NULLIF(SUM(o.gmv), 0),
        2
    ) AS refund_rate_percentage,

    SUM(o.delivery_fee) AS delivery_fee_revenue,

    SUM(0.22 * (o.net_gmv - o.discount)) AS goods_margin,

    SUM(
        TRY_CAST(c.rider_cost_per_order AS DOUBLE)
    ) AS rider_cost,

    COUNT(*) * 7.0 AS packaging_cost,

    SUM(
        0.22 * (o.net_gmv - o.discount)
        + o.delivery_fee
        - TRY_CAST(c.rider_cost_per_order AS DOUBLE)
        - 7.0
    ) AS contribution_before_store_cost

FROM cleaned_order_financials o

LEFT JOIN raw_cost_rider_by_hour c
    ON EXTRACT(HOUR FROM o.created_at_ist)
       = TRY_CAST(c.hour AS INTEGER)

GROUP BY
    CAST(o.created_at_ist AS DATE),
    o.city,
    daypart;


-- ==========================================
-- VIEW 3: FIXED NIGHT STORE COSTS
-- Granularity: Date + City
-- ==========================================

CREATE OR REPLACE VIEW vw_night_store_costs AS

WITH date_range AS (
    SELECT
        CAST(DATE '2026-09-28' AS DATE) AS start_date,
        MAX(CAST(created_at_ist AS DATE)) AS end_date
    FROM cleaned_orders
),

calendar AS (
    SELECT
        CAST(generate_series AS DATE) AS night_date
    FROM date_range,
    generate_series(
        start_date,
        end_date,
        INTERVAL '1 day'
    )
),

enabled_stores AS (
    SELECT
        store_id,
        city
    FROM raw_stores
    WHERE lower(trim(night_enabled)) = 'true'
)

SELECT
    c.night_date AS order_date,
    s.city,
    COUNT(*) AS enabled_store_count,
    COUNT(*) AS store_nights,
    COUNT(*) * 2300.0 AS fixed_night_store_cost

FROM calendar c
CROSS JOIN enabled_stores s

GROUP BY
    c.night_date,
    s.city;


-- ==========================================
-- VIEW 4: EXPERIMENT PERFORMANCE
-- Granularity: Experiment Group
-- ==========================================

CREATE OR REPLACE VIEW vw_experiment_performance AS

WITH user_metrics AS (

    SELECT
        a.customer_id,
        a.experiment_group,

        COUNT(o.order_id) AS night_orders,

        CASE
            WHEN COUNT(o.order_id) > 0 THEN 1
            ELSE 0
        END AS has_night_order,

        SUM(o.gmv) AS night_gmv,

        SUM(o.net_gmv) AS night_net_gmv,

        SUM(o.delivery_fee) AS delivery_fee_revenue,

        SUM(
            0.22 * (o.net_gmv - o.discount)
        ) AS goods_margin,

        SUM(
            TRY_CAST(c.rider_cost_per_order AS DOUBLE)
        ) AS rider_cost,

        COUNT(o.order_id) * 7.0 AS packaging_cost

    FROM raw_experiment_assignment a

    LEFT JOIN cleaned_order_financials o
        ON a.customer_id = o.customer_id
        AND EXTRACT(HOUR FROM o.created_at_ist) < 4
        AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'

    LEFT JOIN raw_cost_rider_by_hour c
        ON EXTRACT(HOUR FROM o.created_at_ist)
           = TRY_CAST(c.hour AS INTEGER)

    GROUP BY
        a.customer_id,
        a.experiment_group
)

SELECT
    experiment_group,

    COUNT(*) AS assigned_users,

    SUM(night_orders) AS total_night_orders,

    ROUND(
        SUM(night_orders) * 1.0 / COUNT(*),
        4
    ) AS night_orders_per_assigned_user,

    SUM(has_night_order) AS users_with_night_orders,

    ROUND(
        100.0 * SUM(has_night_order) / COUNT(*),
        2
    ) AS night_order_conversion_percentage,

    ROUND(
        SUM(night_gmv) / NULLIF(SUM(night_orders), 0),
        2
    ) AS night_aov,

    SUM(delivery_fee_revenue) AS delivery_fee_revenue,

    SUM(goods_margin) AS goods_margin,

    SUM(rider_cost) AS rider_cost,

    SUM(packaging_cost) AS packaging_cost,

    SUM(
        COALESCE(goods_margin, 0)
        + COALESCE(delivery_fee_revenue, 0)
        - COALESCE(rider_cost, 0)
        - COALESCE(packaging_cost, 0)
    ) AS total_contribution_before_store_cost,

    ROUND(
        SUM(
            COALESCE(goods_margin, 0)
            + COALESCE(delivery_fee_revenue, 0)
            - COALESCE(rider_cost, 0)
            - COALESCE(packaging_cost, 0)
        ) / COUNT(*),
        2
    ) AS contribution_per_assigned_user

FROM user_metrics

GROUP BY experiment_group;


-- ==========================================
-- VIEW 5: WEEKLY EXPERIMENT TRENDS
-- Corrected fixed-cohort denominator
-- ==========================================

CREATE OR REPLACE VIEW vw_weekly_experiment_trends AS

WITH week_calendar AS (

    SELECT
        CAST(generate_series AS DATE) AS experiment_week

    FROM generate_series(
        DATE '2026-09-28',
        DATE '2026-11-16',
        INTERVAL '7 days'
    )
),

user_week AS (

    SELECT
        w.experiment_week,
        a.customer_id,
        a.experiment_group,

        COUNT(o.order_id) AS night_orders

    FROM week_calendar w

    CROSS JOIN raw_experiment_assignment a

    LEFT JOIN cleaned_order_financials o
        ON a.customer_id = o.customer_id

        AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'

        AND EXTRACT(HOUR FROM o.created_at_ist) < 4

        AND CAST(
            DATE_TRUNC('week', o.created_at_ist)
            AS DATE
        ) = w.experiment_week

    GROUP BY
        w.experiment_week,
        a.customer_id,
        a.experiment_group
)

SELECT
    experiment_week,
    experiment_group,

    COUNT(*) AS assigned_users,

    SUM(night_orders) AS total_night_orders,

    SUM(
        CASE WHEN night_orders > 0 THEN 1 ELSE 0 END
    ) AS users_with_night_orders,

    ROUND(
        SUM(night_orders) * 1.0 / COUNT(*),
        5
    ) AS night_orders_per_assigned_user,

    ROUND(
        100.0 *
        SUM(CASE WHEN night_orders > 0 THEN 1 ELSE 0 END)
        / COUNT(*),
        2
    ) AS weekly_conversion_percentage

FROM user_week

GROUP BY
    experiment_week,
    experiment_group;


-- ==========================================
-- VIEW 6: WEEKLY EXPERIMENT LIFT
-- ==========================================

CREATE OR REPLACE VIEW vw_weekly_experiment_lift AS

SELECT
    experiment_week,

    MAX(
        CASE WHEN experiment_group = 'control'
        THEN night_orders_per_assigned_user END
    ) AS control_orders_per_user,

    MAX(
        CASE WHEN experiment_group = 'free_delivery'
        THEN night_orders_per_assigned_user END
    ) AS treatment_orders_per_user,

    ROUND(
        100.0 * (
            MAX(CASE WHEN experiment_group = 'free_delivery'
                THEN night_orders_per_assigned_user END)
            /
            NULLIF(
                MAX(CASE WHEN experiment_group = 'control'
                    THEN night_orders_per_assigned_user END),
                0
            ) - 1
        ),
        2
    ) AS treatment_lift_percentage

FROM vw_weekly_experiment_trends

GROUP BY experiment_week;

CREATE OR REPLACE VIEW vw_night_city_profitability AS
SELECT
    s.order_date,
    s.city,
    s.enabled_store_count,
    s.store_nights,
    COALESCE(n.total_orders, 0) AS night_orders,
    COALESCE(n.contribution_before_store_cost, 0)
        AS contribution_before_store_cost,
    s.fixed_night_store_cost,
    COALESCE(n.contribution_before_store_cost, 0)
        - s.fixed_night_store_cost
        AS contribution_after_store_cost
FROM vw_night_store_costs s
LEFT JOIN vw_night_operations n
    ON s.order_date = n.order_date
    AND s.city = n.city
    AND n.daypart = 'Night';

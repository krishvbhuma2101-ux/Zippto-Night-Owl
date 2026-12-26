-- ============================================================
-- M4 - EXPERIMENT ANALYSIS
-- STEP 1: RANDOMIZATION INTEGRITY
-- ============================================================

-- Check 1: Overall assignment integrity

SELECT
    COUNT(*) AS total_assignment_rows,
    COUNT(DISTINCT customer_id) AS unique_assigned_users,
    COUNT(*) - COUNT(DISTINCT customer_id)
        AS duplicate_assignment_rows
FROM raw_experiment_assignment;


-- Check 2: Distribution across experiment groups

SELECT
    experiment_group,

    COUNT(*) AS assigned_users,

    ROUND(
        100.0 * COUNT(*) /
        SUM(COUNT(*)) OVER (),
        2
    ) AS allocation_percentage,

    MIN(assigned_at) AS first_assignment_date,
    MAX(assigned_at) AS last_assignment_date

FROM raw_experiment_assignment

GROUP BY experiment_group
ORDER BY experiment_group;

-- Check 3: Pre-experiment behaviour balance

WITH pre_experiment AS (
    SELECT
        a.customer_id,
        a.experiment_group,
        COUNT(o.order_id) AS pre_experiment_orders,
        COALESCE(SUM(o.gmv), 0) AS pre_experiment_gmv
    FROM raw_experiment_assignment a
    LEFT JOIN cleaned_orders o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist < CAST(a.assigned_at AS TIMESTAMP)
    GROUP BY
        a.customer_id,
        a.experiment_group
)

SELECT
    experiment_group,
    COUNT(*) AS assigned_users,

    ROUND(AVG(pre_experiment_orders), 4)
        AS avg_pre_experiment_orders_per_user,

    ROUND(AVG(pre_experiment_gmv), 2)
        AS avg_pre_experiment_gmv_per_user,

    ROUND(
        SUM(pre_experiment_gmv) /
        NULLIF(SUM(pre_experiment_orders), 0),
        2
    ) AS pre_experiment_aov,

    COUNT(*) FILTER (
        WHERE pre_experiment_orders = 0
    ) AS users_with_no_pre_experiment_orders

FROM pre_experiment
GROUP BY experiment_group
ORDER BY experiment_group;

-- Check 5: Customer profile balance across experiment groups

WITH customer_profile AS (
    SELECT
        a.customer_id,
        a.experiment_group,
        c.city,
        TRY_CAST(c.signup_date AS DATE) AS signup_date
    FROM raw_experiment_assignment a
    LEFT JOIN raw_customers c
        ON a.customer_id = c.customer_id
)

SELECT
    experiment_group,
    city,
    COUNT(*) AS assigned_users,
    ROUND(
        100.0 * COUNT(*) /
        SUM(COUNT(*)) OVER (PARTITION BY experiment_group),
        2
    ) AS percentage_of_group,
    ROUND(
        AVG(DATE_DIFF(
            'day',
            signup_date,
            DATE '2026-09-28'
        )),
        1
    ) AS avg_customer_tenure_days
FROM customer_profile
GROUP BY experiment_group, city
ORDER BY city, experiment_group;

-- ============================================================
-- M4 - STEP 2: EXPERIMENT IMPACT
-- ============================================================

WITH user_metrics AS (
    SELECT
        a.customer_id,
        a.experiment_group,

        COUNT(o.order_id) AS night_orders,

        COALESCE(SUM(o.gmv), 0) AS night_gmv,

        COALESCE(SUM(o.net_gmv), 0) AS night_net_gmv,

        COALESCE(SUM(
            0.22 * (o.net_gmv - o.discount)
            + o.delivery_fee
            - TRY_CAST(c.rider_cost_per_order AS DOUBLE)
            - 7.0
        ), 0) AS night_contribution_before_store_cost

    FROM raw_experiment_assignment a

    LEFT JOIN cleaned_order_financials o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
        AND EXTRACT(HOUR FROM o.created_at_ist) < 4

    LEFT JOIN raw_cost_rider_by_hour c
        ON EXTRACT(HOUR FROM o.created_at_ist)
            = TRY_CAST(c.hour AS INTEGER)

    GROUP BY a.customer_id, a.experiment_group
)

SELECT
    experiment_group,
    COUNT(*) AS assigned_users,
    SUM(night_orders) AS total_night_orders,

    ROUND(AVG(night_orders), 4)
        AS night_orders_per_user,

    ROUND(
        100.0 * COUNT(*) FILTER (WHERE night_orders > 0)
        / COUNT(*), 2
    ) AS percentage_users_with_night_orders,

    ROUND(
        SUM(night_gmv) / NULLIF(SUM(night_orders), 0), 2
    ) AS night_aov,

    ROUND(
        AVG(night_contribution_before_store_cost), 2
    ) AS contribution_before_store_cost_per_user

FROM user_metrics
GROUP BY experiment_group
ORDER BY experiment_group;


-- ============================================================
-- M4 - STEP 3: STATISTICAL SIGNIFICANCE
-- ============================================================

WITH user_metrics AS (
    SELECT
        a.customer_id,
        a.experiment_group,
        COUNT(o.order_id) AS night_orders
    FROM raw_experiment_assignment a
    LEFT JOIN cleaned_orders o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
        AND EXTRACT(HOUR FROM o.created_at_ist) < 4
    GROUP BY
        a.customer_id,
        a.experiment_group
),

group_stats AS (
    SELECT
        experiment_group,
        COUNT(*) AS users,
        AVG(night_orders) AS avg_orders,
        VAR_SAMP(night_orders) AS variance_orders,

        SUM(
            CASE WHEN night_orders > 0 THEN 1 ELSE 0 END
        ) AS converting_users

    FROM user_metrics
    GROUP BY experiment_group
),

comparison AS (
    SELECT
        c.users AS control_users,
        t.users AS treatment_users,

        c.avg_orders AS control_avg_orders,
        t.avg_orders AS treatment_avg_orders,

        c.variance_orders AS control_variance,
        t.variance_orders AS treatment_variance,

        c.converting_users AS control_converters,
        t.converting_users AS treatment_converters

    FROM group_stats c
    CROSS JOIN group_stats t

    WHERE c.experiment_group = 'control'
      AND t.experiment_group = 'free_delivery'
),

test_statistics AS (
    SELECT
        *,

        -- Welch two-sample test for average order frequency
        (
            treatment_avg_orders - control_avg_orders
        )
        / SQRT(
            control_variance / control_users
            + treatment_variance / treatment_users
        ) AS orders_z_score,

        -- Two-proportion z-test for customer conversion
        (
            treatment_converters * 1.0 / treatment_users
            - control_converters * 1.0 / control_users
        )
        / SQRT(
            (
                (treatment_converters + control_converters) * 1.0
                / (treatment_users + control_users)
            )
            *
            (
                1.0 -
                (treatment_converters + control_converters) * 1.0
                / (treatment_users + control_users)
            )
            *
            (
                1.0 / treatment_users
                + 1.0 / control_users
            )
        ) AS conversion_z_score

    FROM comparison
)

SELECT
    ROUND(orders_z_score, 6) AS orders_z_score,
    ROUND(conversion_z_score, 6) AS conversion_z_score

FROM test_statistics;



-- ============================================================
-- M4 - STEP 4: 95% CONFIDENCE INTERVALS
-- ============================================================

WITH user_metrics AS (
    SELECT
        a.customer_id,
        a.experiment_group,
        COUNT(o.order_id) AS night_orders
    FROM raw_experiment_assignment a
    LEFT JOIN cleaned_orders o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
        AND EXTRACT(HOUR FROM o.created_at_ist) < 4
    GROUP BY
        a.customer_id,
        a.experiment_group
),

group_stats AS (
    SELECT
        experiment_group,
        COUNT(*) AS users,
        AVG(night_orders) AS avg_orders,
        VAR_SAMP(night_orders) AS variance_orders,

        SUM(
            CASE WHEN night_orders > 0 THEN 1 ELSE 0 END
        ) AS converting_users

    FROM user_metrics
    GROUP BY experiment_group
),

comparison AS (
    SELECT
        c.users AS control_users,
        t.users AS treatment_users,

        c.avg_orders AS control_avg_orders,
        t.avg_orders AS treatment_avg_orders,

        c.variance_orders AS control_variance,
        t.variance_orders AS treatment_variance,

        c.converting_users AS control_converters,
        t.converting_users AS treatment_converters

    FROM group_stats c
    CROSS JOIN group_stats t

    WHERE c.experiment_group = 'control'
      AND t.experiment_group = 'free_delivery'
),

intervals AS (
    SELECT
        *,

        -- Difference in average night orders per user
        treatment_avg_orders - control_avg_orders
            AS orders_difference,

        -- Standard error for difference in means
        SQRT(
            control_variance / control_users
            + treatment_variance / treatment_users
        ) AS orders_standard_error,

        -- Difference in customer conversion proportions
        treatment_converters * 1.0 / treatment_users
        - control_converters * 1.0 / control_users
            AS conversion_difference,

        -- Standard error for difference in proportions
        SQRT(
            (
                (treatment_converters * 1.0 / treatment_users)
                * (1.0 - treatment_converters * 1.0 / treatment_users)
                / treatment_users
            )
            +
            (
                (control_converters * 1.0 / control_users)
                * (1.0 - control_converters * 1.0 / control_users)
                / control_users
            )
        ) AS conversion_standard_error

    FROM comparison
)

SELECT
    -- Night orders per assigned user
    ROUND(orders_difference, 6)
        AS orders_difference,

    ROUND(orders_difference * 100.0 / control_avg_orders, 2)
        AS orders_relative_lift_percentage,

    ROUND(
        orders_difference - 1.96 * orders_standard_error, 6
    ) AS orders_ci_lower,

    ROUND(
        orders_difference + 1.96 * orders_standard_error, 6
    ) AS orders_ci_upper,

    -- Customer conversion
    ROUND(conversion_difference * 100.0, 4)
        AS conversion_difference_percentage_points,

    ROUND(
        (conversion_difference - 1.96 * conversion_standard_error)
        * 100.0, 4
    ) AS conversion_ci_lower_percentage_points,

    ROUND(
        (conversion_difference + 1.96 * conversion_standard_error)
        * 100.0, 4
    ) AS conversion_ci_upper_percentage_points

FROM intervals;


-- ============================================================
-- M4 - STEP 5: WEEKLY EXPERIMENT TREND
-- ============================================================

SELECT
    DATE_TRUNC('week', o.created_at_ist)::DATE AS experiment_week,

    a.experiment_group,

    COUNT(*) AS night_orders,

    COUNT(DISTINCT o.customer_id) AS active_night_customers,

    ROUND(
        COUNT(*) * 1.0 /
        COUNT(DISTINCT o.customer_id), 4
    ) AS orders_per_active_customer

FROM cleaned_orders o

INNER JOIN raw_experiment_assignment a
    ON o.customer_id = a.customer_id

WHERE o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
  AND EXTRACT(HOUR FROM o.created_at_ist) < 4

GROUP BY
    DATE_TRUNC('week', o.created_at_ist)::DATE,
    a.experiment_group

ORDER BY
    experiment_week,
    a.experiment_group;


-- ============================================================
-- M4 - STEP 6: WEEKLY ORDERS PER ASSIGNED USER
-- ============================================================

WITH weekly_orders AS (
    SELECT
        DATE_TRUNC('week', o.created_at_ist)::DATE AS experiment_week,
        a.experiment_group,

        COUNT(o.order_id) AS night_orders,

        COUNT(DISTINCT o.customer_id) AS active_customers

    FROM cleaned_orders o

    INNER JOIN raw_experiment_assignment a
        ON o.customer_id = a.customer_id

    WHERE o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
      AND EXTRACT(HOUR FROM o.created_at_ist) < 4

    GROUP BY
        DATE_TRUNC('week', o.created_at_ist)::DATE,
        a.experiment_group
),

experiment_weeks AS (
    SELECT DISTINCT experiment_week
    FROM weekly_orders
),

assigned_users AS (
    SELECT
        experiment_group,
        COUNT(*) AS total_assigned_users
    FROM raw_experiment_assignment
    GROUP BY experiment_group
)

SELECT
    w.experiment_week,
    a.experiment_group,

    a.total_assigned_users,

    COALESCE(o.night_orders, 0) AS night_orders,

    COALESCE(o.active_customers, 0) AS active_customers,

    ROUND(
        COALESCE(o.night_orders, 0) * 1.0
        / a.total_assigned_users, 4
    ) AS night_orders_per_assigned_user,

    ROUND(
        100.0 * COALESCE(o.active_customers, 0)
        / a.total_assigned_users, 2
    ) AS weekly_customer_conversion_percentage

FROM experiment_weeks w

CROSS JOIN assigned_users a

LEFT JOIN weekly_orders o
    ON w.experiment_week = o.experiment_week
    AND a.experiment_group = o.experiment_group

ORDER BY
    w.experiment_week,
    a.experiment_group;



-- ============================================================
-- M4 - STEP 7: EARLY VS LATE EXPERIMENT EFFECT
-- ============================================================

WITH user_period_orders AS (
    SELECT
        a.customer_id,
        a.experiment_group,

        COUNT(*) FILTER (
            WHERE o.created_at_ist < TIMESTAMP '2026-10-12 00:00:00'
        ) AS early_orders,

        COUNT(*) FILTER (
            WHERE o.created_at_ist >= TIMESTAMP '2026-10-12 00:00:00'
              AND o.created_at_ist < TIMESTAMP '2026-11-23 00:00:00'
        ) AS late_orders

    FROM raw_experiment_assignment a

    LEFT JOIN cleaned_orders o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
        AND o.created_at_ist < TIMESTAMP '2026-11-23 00:00:00'
        AND EXTRACT(HOUR FROM o.created_at_ist) < 4

    GROUP BY
        a.customer_id,
        a.experiment_group
),

user_changes AS (
    SELECT
        *,
        late_orders - early_orders AS change_in_orders
    FROM user_period_orders
)

SELECT
    experiment_group,

    COUNT(*) AS assigned_users,

    ROUND(AVG(early_orders), 4) AS early_orders_per_user,

    ROUND(AVG(late_orders), 4) AS late_orders_per_user,

    ROUND(AVG(change_in_orders), 4) AS change_per_user,

    ROUND(AVG(early_orders) * 1000, 2)
        AS early_orders_per_1000_users,

    ROUND(AVG(late_orders) * 1000, 2)
        AS late_orders_per_1000_users

FROM user_changes

GROUP BY experiment_group

ORDER BY experiment_group;


-- M4 - STEP 7: TEST WHETHER THE TREATMENT EFFECT FADED

WITH user_period_orders AS (
    SELECT
        a.customer_id,
        a.experiment_group,

        COUNT(*) FILTER (
            WHERE o.created_at_ist < TIMESTAMP '2026-10-12 00:00:00'
        ) AS early_orders,

        COUNT(*) FILTER (
            WHERE o.created_at_ist >= TIMESTAMP '2026-10-12 00:00:00'
              AND o.created_at_ist < TIMESTAMP '2026-11-23 00:00:00'
        ) AS late_orders

    FROM raw_experiment_assignment a

    LEFT JOIN cleaned_orders o
        ON a.customer_id = o.customer_id
       AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
       AND o.created_at_ist < TIMESTAMP '2026-11-23 00:00:00'
       AND EXTRACT(HOUR FROM o.created_at_ist) < 4

    GROUP BY
        a.customer_id,
        a.experiment_group
),

user_weekly_rates AS (
    SELECT
        customer_id,
        experiment_group,

        early_orders / 2.0 AS early_orders_per_week,
        late_orders / 6.0 AS late_orders_per_week,

        (late_orders / 6.0) - (early_orders / 2.0)
            AS change_in_weekly_orders

    FROM user_period_orders
),

group_stats AS (
    SELECT
        experiment_group,
        COUNT(*) AS users,
        AVG(early_orders_per_week) AS early_avg_weekly_orders,
        AVG(late_orders_per_week) AS late_avg_weekly_orders,
        AVG(change_in_weekly_orders) AS avg_change,
        VAR_SAMP(change_in_weekly_orders) AS variance_change

    FROM user_weekly_rates
    GROUP BY experiment_group
),

comparison AS (
    SELECT
        c.users AS control_users,
        t.users AS treatment_users,

        c.early_avg_weekly_orders AS control_early,
        t.early_avg_weekly_orders AS treatment_early,

        c.late_avg_weekly_orders AS control_late,
        t.late_avg_weekly_orders AS treatment_late,

        c.avg_change AS control_change,
        t.avg_change AS treatment_change,

        c.variance_change AS control_variance,
        t.variance_change AS treatment_variance

    FROM group_stats c
    CROSS JOIN group_stats t

    WHERE c.experiment_group = 'control'
      AND t.experiment_group = 'free_delivery'
),

test_result AS (
    SELECT
        *,
        treatment_change - control_change
            AS difference_in_changes,

        SQRT(
            control_variance / control_users
            + treatment_variance / treatment_users
        ) AS standard_error

    FROM comparison
)

SELECT
    ROUND(control_early, 6) AS control_early_weekly_orders,
    ROUND(treatment_early, 6) AS treatment_early_weekly_orders,

    ROUND(control_late, 6) AS control_late_weekly_orders,
    ROUND(treatment_late, 6) AS treatment_late_weekly_orders,

    ROUND(treatment_early - control_early, 6)
        AS early_treatment_effect,

    ROUND(treatment_late - control_late, 6)
        AS late_treatment_effect,

    ROUND(difference_in_changes, 6)
        AS difference_in_changes,

    ROUND(difference_in_changes / standard_error, 6)
        AS z_score

FROM test_result;

-- M4 - STEP 8: FINANCIAL IMPACT OF FREE DELIVERY

WITH user_metrics AS (
    SELECT
        a.customer_id,
        a.experiment_group,

        COUNT(o.order_id) AS night_orders,

        COALESCE(SUM(o.gmv), 0) AS original_gmv,
        COALESCE(SUM(o.net_gmv), 0) AS net_gmv,
        COALESCE(SUM(o.discount), 0) AS discounts,
        COALESCE(SUM(o.delivery_fee), 0) AS delivery_fee_revenue,

        COALESCE(
            SUM(0.22 * (o.gmv - o.discount)),
            0
        ) AS goods_margin_original_gmv,

        COALESCE(
            SUM(0.22 * (o.net_gmv - o.discount)),
            0
        ) AS goods_margin_net_gmv,

        COALESCE(
            SUM(TRY_CAST(c.rider_cost_per_order AS DOUBLE)),
            0
        ) AS rider_cost,

        COUNT(o.order_id) * 7.0 AS packaging_cost

    FROM raw_experiment_assignment a

    LEFT JOIN cleaned_order_financials o
        ON a.customer_id = o.customer_id
       AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
       AND o.created_at_ist < TIMESTAMP '2026-11-23 00:00:00'
       AND EXTRACT(HOUR FROM o.created_at_ist) < 4

    LEFT JOIN raw_cost_rider_by_hour c
        ON TRY_CAST(c.hour AS INTEGER) =
           EXTRACT(HOUR FROM o.created_at_ist)

    GROUP BY
        a.customer_id,
        a.experiment_group
),

group_summary AS (
    SELECT
        experiment_group,

        COUNT(*) AS assigned_users,
        SUM(night_orders) AS night_orders,

        SUM(original_gmv) AS original_gmv,
        SUM(net_gmv) AS net_gmv,
        SUM(discounts) AS discounts,
        SUM(delivery_fee_revenue) AS delivery_fee_revenue,

        SUM(goods_margin_original_gmv) AS goods_margin_original_gmv,
        SUM(goods_margin_net_gmv) AS goods_margin_net_gmv,

        SUM(rider_cost) AS rider_cost,
        SUM(packaging_cost) AS packaging_cost

    FROM user_metrics
    GROUP BY experiment_group
)

SELECT
    experiment_group,
    assigned_users,
    night_orders,

    ROUND(delivery_fee_revenue, 2) AS delivery_fee_revenue,

    ROUND(
        delivery_fee_revenue / NULLIF(night_orders, 0),
        2
    ) AS delivery_fee_per_order,

    ROUND(goods_margin_original_gmv, 2)
        AS goods_margin_original_gmv,

    ROUND(goods_margin_net_gmv, 2)
        AS goods_margin_net_gmv,

    ROUND(rider_cost, 2) AS rider_cost,
    ROUND(packaging_cost, 2) AS packaging_cost,

    ROUND(
        goods_margin_original_gmv
        + delivery_fee_revenue
        - rider_cost
        - packaging_cost,
        2
    ) AS contribution_original_gmv,

    ROUND(
        goods_margin_net_gmv
        + delivery_fee_revenue
        - rider_cost
        - packaging_cost,
        2
    ) AS contribution_net_gmv,

    ROUND(
        (
            goods_margin_net_gmv
            + delivery_fee_revenue
            - rider_cost
            - packaging_cost
        ) / assigned_users,
        2
    ) AS net_gmv_contribution_per_user,

    ROUND(
        (
            goods_margin_net_gmv
            + delivery_fee_revenue
            - rider_cost
            - packaging_cost
        ) / NULLIF(night_orders, 0),
        2
    ) AS net_gmv_contribution_per_order

FROM group_summary
ORDER BY experiment_group;

-- M4 - STEP 9: BREAK-EVEN DELIVERY FEE

WITH group_metrics AS (
    SELECT
        a.experiment_group,
        COUNT(DISTINCT a.customer_id) AS assigned_users,

        COUNT(o.order_id) AS night_orders,

        COALESCE(
            SUM(
                0.22 * (o.net_gmv - o.discount)
                + o.delivery_fee
                - TRY_CAST(c.rider_cost_per_order AS DOUBLE)
                - 7.0
            ),
            0
        ) AS contribution

    FROM raw_experiment_assignment a

    LEFT JOIN cleaned_order_financials o
        ON a.customer_id = o.customer_id
       AND o.created_at_ist >= TIMESTAMP '2026-09-28 00:00:00'
       AND o.created_at_ist < TIMESTAMP '2026-11-23 00:00:00'
       AND EXTRACT(HOUR FROM o.created_at_ist) < 4

    LEFT JOIN raw_cost_rider_by_hour c
        ON TRY_CAST(c.hour AS INTEGER) =
           EXTRACT(HOUR FROM o.created_at_ist)

    GROUP BY a.experiment_group
),

comparison AS (
    SELECT
        c.assigned_users AS control_users,
        t.assigned_users AS treatment_users,

        c.contribution AS control_contribution,
        t.contribution AS treatment_contribution,

        t.night_orders AS treatment_orders

    FROM group_metrics c
    CROSS JOIN group_metrics t

    WHERE c.experiment_group = 'control'
      AND t.experiment_group = 'free_delivery'
)

SELECT
    ROUND(
        control_contribution / control_users,
        4
    ) AS control_contribution_per_user,

    ROUND(
        treatment_contribution / treatment_users,
        4
    ) AS treatment_contribution_per_user,

    ROUND(
        (
            (control_contribution / control_users) * treatment_users
            - treatment_contribution
        ) / treatment_orders,
        4
    ) AS required_fee_per_treatment_order,

    ROUND(
        (
            (control_contribution / control_users) * treatment_users
            - treatment_contribution
        ),
        2
    ) AS total_contribution_gap

FROM comparison;
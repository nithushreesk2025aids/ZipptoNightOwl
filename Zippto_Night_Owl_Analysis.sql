
-- ============================================================
-- ZIPPTO NIGHT OWL: COMPLETE SQL ANALYSIS
-- Database: SQLite
-- Night hours: 00:00 to 03:59 IST
-- Since launch: 2026-09-28 onwards
-- ============================================================


-- Q1: Total delivered orders

SELECT
    COUNT(*) AS total_delivered_orders
FROM delivered_orders;


-- Q2: Net GMV by city since launch (after refunds)

WITH refund_by_order AS (
    SELECT
        original_order_id,
        SUM(gmv) AS refund_amount
    FROM refund_orders
    GROUP BY original_order_id
)
SELECT
    d.city_clean,
    ROUND(
        SUM(d.gmv + COALESCE(r.refund_amount, 0)), 2
    ) AS net_gmv
FROM delivered_orders d
LEFT JOIN refund_by_order r
    ON d.order_id = r.original_order_id
WHERE d.created_at_ist >= '2026-09-28'
GROUP BY d.city_clean
ORDER BY net_gmv DESC;


-- Q3: Night order share

SELECT
    ROUND(
        100.0 * SUM(
            CASE
                WHEN CAST(SUBSTR(created_at_ist, 12, 2) AS INTEGER)
                     BETWEEN 0 AND 3
                THEN 1 ELSE 0
            END
        ) / COUNT(*), 2
    ) AS night_order_share_percent
FROM delivered_orders
WHERE created_at_ist >= '2026-09-28';


-- Q4: Average order value - Night vs Day

SELECT
    CASE
        WHEN CAST(SUBSTR(created_at_ist, 12, 2) AS INTEGER)
             BETWEEN 0 AND 3
        THEN 'Night'
        ELSE 'Day'
    END AS day_type,
    ROUND(AVG(gmv), 2) AS average_order_value
FROM delivered_orders
WHERE created_at_ist >= '2026-09-28'
GROUP BY day_type;


-- Q5: On-time delivery percentage

SELECT
    CASE
        WHEN CAST(SUBSTR(created_at_ist, 12, 2) AS INTEGER)
             BETWEEN 0 AND 3
        THEN 'Night'
        ELSE 'Day'
    END AS day_type,
    ROUND(
        100.0 * SUM(
            CASE
                WHEN delivered_minutes <= promised_minutes
                THEN 1 ELSE 0
            END
        ) / COUNT(*), 2
    ) AS on_time_percent
FROM delivered_orders
WHERE created_at_ist >= '2026-09-28'
GROUP BY day_type;


-- Q6: Contribution margin per order - Night vs Day

WITH base AS (
    SELECT
        CASE
            WHEN CAST(SUBSTR(d.created_at_ist, 12, 2) AS INTEGER)
                 BETWEEN 0 AND 3
            THEN 'Night'
            ELSE 'Day'
        END AS day_type,

        0.22 * (
            COALESCE(d.gmv, 0) - COALESCE(d.discount, 0)
        ) + COALESCE(d.delivery_fee, 0) AS net_revenue,

        COALESCE(r.rider_cost_per_order, 0) AS rider_cost

    FROM delivered_orders d
    LEFT JOIN rider_cost_by_hour r
        ON r.hour = CAST(
            SUBSTR(d.created_at_ist, 12, 2) AS INTEGER
        )
    WHERE d.created_at_ist >= '2026-09-28'
),
night_store_cost AS (
    SELECT
        COUNT(*) * 2300.0 AS cost_per_night
    FROM stores
    WHERE night_enabled = 1
),
night_count AS (
    SELECT
        CAST(
            julianday(MAX(DATE(created_at_ist)))
            - julianday('2026-09-28') + 1
            AS INTEGER
        ) AS total_nights
    FROM delivered_orders
    WHERE created_at_ist >= '2026-09-28'
)
SELECT
    b.day_type,
    COUNT(*) AS total_orders,
    ROUND(
        (
            SUM(b.net_revenue - b.rider_cost - 7.0)
            -
            CASE
                WHEN b.day_type = 'Night'
                THEN (SELECT cost_per_night FROM night_store_cost)
                     * (SELECT total_nights FROM night_count)
                ELSE 0
            END
        ) / COUNT(*), 2
    ) AS contribution_margin_per_order
FROM base b
GROUP BY b.day_type
ORDER BY b.day_type;


-- Q7: City-wise night contribution per order

WITH refund_by_order AS (
    SELECT
        original_order_id,
        SUM(gmv) AS refund_amount
    FROM refund_orders
    GROUP BY original_order_id
),
night_orders AS (
    SELECT
        d.order_id,
        d.city_clean,

        0.22 * (
            d.gmv - d.discount + COALESCE(r.refund_amount, 0)
        ) + d.delivery_fee
          - 7.0
          - COALESCE(rc.rider_cost_per_order, 0)
          AS order_margin

    FROM delivered_orders d

    LEFT JOIN refund_by_order r
        ON d.order_id = r.original_order_id

    LEFT JOIN rider_cost_by_hour rc
        ON rc.hour = CAST(
            SUBSTR(d.created_at_ist, 12, 2) AS INTEGER
        )

    WHERE d.created_at_ist >= '2026-09-28'
      AND CAST(SUBSTR(d.created_at_ist, 12, 2) AS INTEGER)
          BETWEEN 0 AND 3
),
store_night_cost AS (
    SELECT
        city,
        COUNT(*) * 2300.0 AS total_store_cost
    FROM stores
    WHERE night_enabled = 1
    GROUP BY city
),
night_count AS (
    SELECT
        CAST(
            julianday(MAX(DATE(created_at_ist)))
            - julianday('2026-09-28') + 1
            AS INTEGER
        ) AS total_nights
    FROM delivered_orders
    WHERE created_at_ist >= '2026-09-28'
)
SELECT
    n.city_clean,
    ROUND(
        (
            SUM(n.order_margin)
            - COALESCE(MAX(s.total_store_cost), 0)
              * (SELECT total_nights FROM night_count)
        ) / COUNT(*), 2
    ) AS contribution_per_night_order
FROM night_orders n
LEFT JOIN store_night_cost s
    ON n.city_clean = s.city
GROUP BY n.city_clean
ORDER BY contribution_per_night_order;


-- Q8: Night repeat customer rate

WITH night_customers AS (
    SELECT
        customer_id,
        COUNT(*) AS night_orders
    FROM delivered_orders
    WHERE created_at_ist >= '2026-09-28'
      AND CAST(SUBSTR(created_at_ist, 12, 2) AS INTEGER)
          BETWEEN 0 AND 3
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS total_night_customers,

    SUM(
        CASE WHEN night_orders >= 2
             THEN 1 ELSE 0 END
    ) AS repeat_customers,

    ROUND(
        100.0 * SUM(
            CASE WHEN night_orders >= 2
                 THEN 1 ELSE 0 END
        ) / COUNT(*), 2
    ) AS repeat_rate_percent

FROM night_customers;


-- Q9: Refund rate by Night and Day

WITH refund_data AS (
    SELECT
        d.order_id,

        CASE
            WHEN CAST(SUBSTR(d.created_at_ist, 12, 2) AS INTEGER)
                 BETWEEN 0 AND 3
            THEN 'Night'
            ELSE 'Day'
        END AS day_type,

        d.gmv,
        COALESCE(ABS(r.gmv), 0) AS refunded_gmv

    FROM delivered_orders d

    LEFT JOIN refund_orders r
        ON d.order_id = r.original_order_id

    WHERE d.created_at_ist >= '2026-09-28'
)
SELECT
    day_type,
    ROUND(
        100.0 * SUM(refunded_gmv) / SUM(gmv), 2
    ) AS refund_rate_percent
FROM refund_data
GROUP BY day_type;


-- Q10: Duplicate rows removed

SELECT
    COUNT(*) - COUNT(DISTINCT order_id)
        AS duplicate_rows_removed
FROM raw_orders;


-- Q11: Raw rows with UTC timestamps

SELECT
    COUNT(*) AS utc_timestamp_rows
FROM raw_orders
WHERE created_at LIKE '%Z';


-- Q12: Free delivery experiment lift

WITH customer_orders AS (
    SELECT
        e.customer_id,
        e.experiment_group,
        COUNT(d.order_id) AS night_orders

    FROM experiment_assignment e

    LEFT JOIN delivered_orders d
        ON e.customer_id = d.customer_id
       AND d.created_at_ist >= '2026-09-28'
       AND CAST(SUBSTR(d.created_at_ist, 12, 2) AS INTEGER)
           BETWEEN 0 AND 3

    GROUP BY
        e.customer_id,
        e.experiment_group
),
averages AS (
    SELECT
        experiment_group,
        AVG(night_orders) AS avg_orders
    FROM customer_orders
    GROUP BY experiment_group
)
SELECT
    ROUND(
        MAX(
            CASE WHEN experiment_group = 'control'
                 THEN avg_orders END
        ), 4
    ) AS control_average,

    ROUND(
        MAX(
            CASE WHEN experiment_group = 'free_delivery'
                 THEN avg_orders END
        ), 4
    ) AS free_delivery_average,

    ROUND(
        100.0 * (
            MAX(
                CASE WHEN experiment_group = 'free_delivery'
                     THEN avg_orders END
            )
            /
            MAX(
                CASE WHEN experiment_group = 'control'
                     THEN avg_orders END
            ) - 1
        ), 2
    ) AS lift_percent

FROM averages;

-- END OF SQL ANALYSIS

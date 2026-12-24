
-- ZIPPTO NIGHT OWL: SQL ANALYSIS
-- Database: SQLite
-- Night hours: 00:00 to 03:59 IST
-- Since launch: 2026-09-28 onwards

-- Q1: Total delivered orders
SELECT COUNT(*) AS total_delivered_orders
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
SELECT ROUND(
    100.0 * SUM(CASE
        WHEN CAST(substr(created_at_ist, 12, 2) AS INTEGER)
             BETWEEN 0 AND 3 THEN 1 ELSE 0 END) / COUNT(*), 2
) AS night_order_share_percent
FROM delivered_orders
WHERE created_at_ist >= '2026-09-28';

-- Q4: AOV - Night vs Day
SELECT
    CASE
        WHEN CAST(substr(created_at_ist, 12, 2) AS INTEGER)
             BETWEEN 0 AND 3 THEN 'Night'
        ELSE 'Day'
    END AS day_type,
    ROUND(AVG(gmv), 2) AS average_order_value
FROM delivered_orders
WHERE created_at_ist >= '2026-09-28'
GROUP BY day_type;

-- Q5: On-time delivery percentage
SELECT
    CASE
        WHEN CAST(substr(created_at_ist, 12, 2) AS INTEGER)
             BETWEEN 0 AND 3 THEN 'Night'
        ELSE 'Day'
    END AS day_type,
    ROUND(
        100.0 * SUM(CASE
            WHEN delivered_minutes <= promised_minutes
            THEN 1 ELSE 0 END) / COUNT(*), 2
    ) AS on_time_percent
FROM delivered_orders
WHERE created_at_ist >= '2026-09-28'
GROUP BY day_type;

-- Q6: Contribution margin per order
WITH base AS (
    SELECT
        CASE
            WHEN CAST(substr(created_at_ist, 12, 2) AS INTEGER)
                 BETWEEN 0 AND 3 THEN 'Night'
            ELSE 'Day'
        END AS day_type,
        0.22 * (COALESCE(gmv, 0) - COALESCE(discount, 0))
            + COALESCE(delivery_fee, 0) AS net_revenue,
        CAST(substr(created_at_ist, 12, 2) AS INTEGER) AS order_hour,
        created_at_ist
    FROM delivered_orders
    WHERE created_at_ist >= '2026-09-28'
),
costs AS (
    SELECT
        b.day_type,
        b.net_revenue,
        COALESCE(r.rider_cost_per_order, 0) AS rider_cost
    FROM base b
    LEFT JOIN rider_cost_by_hour r
        ON r.hour = b.order_hour
),
night_cost AS (
    SELECT
        COUNT(*) * 2300.0 *
        (
            julianday((SELECT date(MAX(created_at_ist)) FROM base))
            - julianday('2026-09-28') + 1
        ) AS total_night_store_cost
    FROM stores
    WHERE night_enabled = 1
)
SELECT
    c.day_type,
    COUNT(*) AS total_orders,
    ROUND(
        (
            SUM(c.net_revenue - c.rider_cost - 7.0)
            - CASE
                WHEN c.day_type = 'Night'
                THEN (SELECT total_night_store_cost FROM night_cost)
                ELSE 0
              END
        ) / COUNT(*), 2
    ) AS contribution_margin_per_order
FROM costs c
GROUP BY c.day_type
ORDER BY c.day_type;

-- Q7: City-wise night contribution per order
WITH night_orders AS (
    SELECT
        d.store_id,
        s.city,
        0.22 * (d.gmv - d.discount) + d.delivery_fee
            - 7.0 - r.rider_cost_per_order AS order_margin
    FROM delivered_orders d
    JOIN stores s
        ON d.store_id = s.store_id
    JOIN rider_cost_by_hour r
        ON r.hour = CAST(substr(d.created_at_ist, 12, 2) AS INTEGER)
    WHERE d.created_at_ist >= '2026-09-28'
      AND CAST(substr(d.created_at_ist, 12, 2) AS INTEGER)
          BETWEEN 0 AND 3
),
store_night_cost AS (
    SELECT
        s.city,
        COUNT(*) * 2300.0 AS total_store_cost
    FROM stores s
    CROSS JOIN (
        WITH RECURSIVE days(n) AS (
            SELECT 0
            UNION ALL
            SELECT n + 1
            FROM days
            WHERE n < (
                SELECT CAST(
                    julianday(MAX(date(created_at_ist)))
                    - julianday('2026-09-28') AS INTEGER
                )
                FROM delivered_orders
            )
        )
        SELECT n FROM days
    ) dates
    WHERE s.night_enabled = 1
    GROUP BY s.city
)
SELECT
    n.city,
    ROUND(
        (SUM(n.order_margin) - COALESCE(c.total_store_cost, 0))
        / COUNT(*), 2
    ) AS contribution_per_night_order
FROM night_orders n
LEFT JOIN store_night_cost c
    ON n.city = c.city
GROUP BY n.city
ORDER BY contribution_per_night_order;

-- Q8: Night repeat customer rate
WITH night_customers AS (
    SELECT
        customer_id,
        COUNT(*) AS night_orders
    FROM delivered_orders
    WHERE created_at_ist >= '2026-09-28'
      AND CAST(substr(created_at_ist, 12, 2) AS INTEGER)
          BETWEEN 0 AND 3
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS total_night_customers,
    SUM(CASE WHEN night_orders >= 2 THEN 1 ELSE 0 END)
        AS repeat_customers,
    ROUND(
        100.0 * SUM(CASE WHEN night_orders >= 2 THEN 1 ELSE 0 END)
        / COUNT(*), 2
    ) AS repeat_rate_percent
FROM night_customers;

-- Q9: Refund rate by Night and Day
WITH refund_data AS (
    SELECT
        d.order_id,
        CASE
            WHEN CAST(substr(d.created_at_ist, 12, 2) AS INTEGER)
                 BETWEEN 0 AND 3 THEN 'Night'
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
    COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows_removed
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
        AND CAST(substr(d.created_at_ist, 12, 2) AS INTEGER)
            BETWEEN 0 AND 3
    GROUP BY e.customer_id, e.experiment_group
),
averages AS (
    SELECT
        experiment_group,
        AVG(night_orders) AS avg_orders
    FROM customer_orders
    GROUP BY experiment_group
)
SELECT
    ROUND(MAX(CASE
        WHEN experiment_group = 'control'
        THEN avg_orders END), 4) AS control_average,
    ROUND(MAX(CASE
        WHEN experiment_group = 'free_delivery'
        THEN avg_orders END), 4) AS free_delivery_average,
    ROUND(
        100.0 * (
            MAX(CASE
                WHEN experiment_group = 'free_delivery'
                THEN avg_orders END)
            /
            MAX(CASE
                WHEN experiment_group = 'control'
                THEN avg_orders END) - 1
        ), 2
    ) AS lift_percent
FROM averages;

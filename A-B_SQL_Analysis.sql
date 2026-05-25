create database AB_Testing
use AB_Testing
CREATE TABLE ab_testing_data (
    user_id VARCHAR(20) PRIMARY KEY,
    timestamp DATETIME NOT NULL,
    `group` VARCHAR(15) NOT NULL,          
    landing_page VARCHAR(15) NOT NULL,
    converted TINYINT(1) NOT NULL,
    age INT NOT NULL,
    gender VARCHAR(10),
    location VARCHAR(50),
    session_duration DECIMAL(10, 2),
    pages_visited INT NOT NULL,
    device_type VARCHAR(15),
    purchase_amount DECIMAL(10, 2) DEFAULT 0.00
);
select count(*) from ab_testing_data

-- Q1. Preview the dataset
SELECT * FROM ab_testing_data LIMIT 10;

-- Q2. Count total rows and distinct users
SELECT
    COUNT(*)              AS total_rows,
    COUNT(DISTINCT user_id) AS distinct_users
FROM ab_testing_data;

-- Q3. Column-level summary: distinct values per categorical column
SELECT
    COUNT(DISTINCT 'group')    	  AS distinct_groups,
    COUNT(DISTINCT landing_page)  AS distinct_pages,
    COUNT(DISTINCT gender)        AS distinct_genders,
    COUNT(DISTINCT location)      AS distinct_locations,
    COUNT(DISTINCT device_type)   AS distinct_devices
FROM ab_testing_data;

-- Q4. Check for NULL / missing values in each column
SELECT
    SUM(CASE WHEN user_id          IS NULL THEN 1 ELSE 0 END) AS null_user_id,
    SUM(CASE WHEN timestamp        IS NULL THEN 1 ELSE 0 END) AS null_timestamp,
    SUM(CASE WHEN 'group'       IS NULL THEN 1 ELSE 0 END) AS null_group,
    SUM(CASE WHEN landing_page     IS NULL THEN 1 ELSE 0 END) AS null_landing_page,
    SUM(CASE WHEN converted        IS NULL THEN 1 ELSE 0 END) AS null_converted,
    SUM(CASE WHEN age              IS NULL THEN 1 ELSE 0 END) AS null_age,
    SUM(CASE WHEN purchase_amount  IS NULL THEN 1 ELSE 0 END) AS null_purchase
FROM ab_testing_data;

-- Q5. Min, Max, Avg for numeric columns
SELECT
    MIN(age)              AS min_age,
    MAX(age)              AS max_age,
    ROUND(AVG(age), 2)    AS avg_age,
    MIN(session_duration) AS min_session,
    MAX(session_duration) AS max_session,
    ROUND(AVG(session_duration), 2) AS avg_session,
    MIN(purchase_amount)  AS min_purchase,
    MAX(purchase_amount)  AS max_purchase,
    ROUND(AVG(purchase_amount), 2)  AS avg_purchase
FROM ab_testing_data;


-- ============================================================
-- SECTION 2: DATA QUALITY & CLEANING
-- ============================================================

-- Q6. Detect mismatches: control should see old_page, treatment should see new_page
SELECT
    'group',
    landing_page,
    COUNT(*) AS mismatch_count
FROM ab_testing_data
WHERE
    ('group' = 'control'   AND landing_page = 'new_page')
 OR ('group' = 'treatment' AND landing_page = 'old_page')
GROUP BY 'group', landing_page;

-- Q7. Find duplicate user_ids (users appearing more than once)
SELECT
    user_id,
    COUNT(*) AS occurrences
FROM ab_testing_data
GROUP BY user_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC
LIMIT 20;

-- Q8. Count total duplicates
SELECT COUNT(*) AS total_duplicate_rows
FROM ab_testing_data
WHERE user_id IN (
    SELECT user_id
    FROM ab_testing_data
    GROUP BY user_id
    HAVING COUNT(*) > 1
);

-- Q9. Clean dataset CTE: remove mismatches + keep first occurrence per user
WITH cleaned AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY timestamp ASC) AS rn
    FROM ab_testing_data
    WHERE NOT (
        ('group' = 'control'   AND landing_page = 'new_page') OR
        ('group' = 'treatment' AND landing_page = 'old_page')
    )
)
SELECT *
FROM cleaned
WHERE rn = 1;

-- Q10. Verify group balance after cleaning
WITH cleaned AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY timestamp ASC) AS rn
    FROM ab_testing_data
    WHERE NOT (
        (group_name = 'control'   AND landing_page = 'new_page') OR
        (group_name = 'treatment' AND landing_page = 'old_page')
    )
)
SELECT
    group_name,
    COUNT(*)  AS user_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct_share
FROM cleaned
WHERE rn = 1
GROUP BY group_name;


-- ============================================================
-- SECTION 3: CONVERSION RATE ANALYSIS
-- ============================================================

-- Q11. Overall conversion rate
SELECT
    COUNT(*)                                          AS total_users,
    SUM(converted)                                    AS total_conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)       AS cvr_pct
FROM ab_testing_data;

-- Q12. Conversion rate by group (most important query)
SELECT
    group_name,
    COUNT(*)                                          AS total_users,
    SUM(converted)                                    AS conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)       AS cvr_pct
FROM ab_testing_data
GROUP BY group_name
ORDER BY group_name;

-- Q13. Absolute and relative lift of treatment over control
WITH cvr AS (
    SELECT
        group_name,
        ROUND(SUM(converted) * 100.0 / COUNT(*), 4) AS cvr_pct
    FROM ab_testing_data
    GROUP BY group_name
),
ctrl AS (SELECT cvr_pct FROM cvr WHERE group_name = 'control'),
trt  AS (SELECT cvr_pct FROM cvr WHERE group_name = 'treatment')
SELECT
    ctrl.cvr_pct                                          AS control_cvr,
    trt.cvr_pct                                           AS treatment_cvr,
    ROUND(trt.cvr_pct - ctrl.cvr_pct, 4)                 AS absolute_lift_pp,
    ROUND((trt.cvr_pct - ctrl.cvr_pct) / ctrl.cvr_pct * 100, 2) AS relative_lift_pct
FROM ctrl, trt;

-- Q14. Conversion rate by landing page
SELECT
    landing_page,
    COUNT(*)                                          AS total_users,
    SUM(converted)                                    AS conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)       AS cvr_pct
FROM ab_testing_data
GROUP BY landing_page;

-- Q15. Cross-tab: group x converted (contingency table for chi-square)
SELECT
    group_name,
    SUM(CASE WHEN converted = 0 THEN 1 ELSE 0 END) AS not_converted,
    SUM(CASE WHEN converted = 1 THEN 1 ELSE 0 END) AS converted_count,
    COUNT(*)                                        AS total
FROM ab_testing_data
GROUP BY group_name;


-- ============================================================
-- SECTION 4: SEGMENTATION ANALYSIS
-- ============================================================

-- Q16. CVR by group and device type
SELECT
    device_type,
    group_name,
    COUNT(*)                                         AS users,
    SUM(converted)                                   AS conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct
FROM ab_testing_data
GROUP BY device_type, group_name
ORDER BY device_type, group_name;

-- Q17. CVR by group and gender
SELECT
    gender,
    group_name,
    COUNT(*)                                         AS users,
    SUM(converted)                                   AS conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct
FROM ab_testing_data
GROUP BY gender, group_name
ORDER BY gender, group_name;

-- Q18. CVR by group and location (country)
SELECT
    location,
    group_name,
    COUNT(*)                                         AS users,
    SUM(converted)                                   AS conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct
FROM ab_testing_data
GROUP BY location, group_name
ORDER BY location, group_name;

-- Q19. CVR by age group (binned) and group
SELECT
    CASE
        WHEN age BETWEEN 18 AND 25 THEN '18-25'
        WHEN age BETWEEN 26 AND 35 THEN '26-35'
        WHEN age BETWEEN 36 AND 45 THEN '36-45'
        WHEN age BETWEEN 46 AND 55 THEN '46-55'
        ELSE '56-65'
    END                                              AS age_group,
    group_name,
    COUNT(*)                                         AS users,
    SUM(converted)                                   AS conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct
FROM ab_testing_data
GROUP BY age_group, group_name
ORDER BY age_group, group_name;

-- Q20. Relative lift per location (pivot-style using CASE WHEN)
SELECT
    location,
    ROUND(MAX(CASE WHEN group_name='control'   THEN cvr END), 4) AS ctrl_cvr,
    ROUND(MAX(CASE WHEN group_name='treatment' THEN cvr END), 4) AS trt_cvr,
    ROUND(MAX(CASE WHEN group_name='treatment' THEN cvr END)
        - MAX(CASE WHEN group_name='control'   THEN cvr END), 4) AS abs_lift,
    ROUND(
        (MAX(CASE WHEN group_name='treatment' THEN cvr END)
       - MAX(CASE WHEN group_name='control'   THEN cvr END))
       / MAX(CASE WHEN group_name='control'  THEN cvr END) * 100
    , 2) AS rel_lift_pct
FROM (
    SELECT
        location,
        group_name,
        SUM(converted) * 100.0 / COUNT(*) AS cvr
    FROM ab_testing_data
    GROUP BY location, group_name
) sub
GROUP BY location
ORDER BY rel_lift_pct DESC;

-- Q21. Top 5 highest-converting segments (location + device + group)
SELECT
    location,
    device_type,
    group_name,
    COUNT(*)                                         AS users,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct
FROM ab_testing_data
GROUP BY location, device_type, group_name
HAVING COUNT(*) >= 100
ORDER BY cvr_pct DESC
LIMIT 5;


-- ============================================================
-- SECTION 5: REVENUE ANALYSIS
-- ============================================================

-- Q22. Revenue summary by group
SELECT
    group_name,
    COUNT(*)                                          AS total_users,
    SUM(converted)                                    AS conversions,
    ROUND(SUM(purchase_amount), 2)                    AS total_revenue,
    ROUND(AVG(purchase_amount), 4)                    AS avg_revenue_per_user,
    ROUND(SUM(purchase_amount) / NULLIF(SUM(converted),0), 2) AS avg_order_value
FROM ab_testing_data
GROUP BY group_name;

-- Q23. Revenue per user by device type and group
SELECT
    device_type,
    group_name,
    ROUND(AVG(purchase_amount), 4)                    AS avg_revenue_per_user,
    ROUND(SUM(purchase_amount), 2)                    AS total_revenue
FROM ab_testing_data
GROUP BY device_type, group_name
ORDER BY device_type, group_name;

-- Q24. Revenue lift from treatment vs control
WITH rev AS (
    SELECT
        group_name,
        AVG(purchase_amount) AS avg_rev
    FROM ab_testing_data
    GROUP BY group_name
)
SELECT
    MAX(CASE WHEN group_name='control'   THEN avg_rev END) AS ctrl_avg_rev,
    MAX(CASE WHEN group_name='treatment' THEN avg_rev END) AS trt_avg_rev,
    ROUND(
        MAX(CASE WHEN group_name='treatment' THEN avg_rev END)
      - MAX(CASE WHEN group_name='control'   THEN avg_rev END), 4
    ) AS abs_revenue_lift,
    ROUND(
        (MAX(CASE WHEN group_name='treatment' THEN avg_rev END)
       - MAX(CASE WHEN group_name='control'   THEN avg_rev END))
       / MAX(CASE WHEN group_name='control'   THEN avg_rev END) * 100
    , 2) AS rel_revenue_lift_pct
FROM rev;

-- Q25. Revenue bucket distribution (converted users only)
SELECT
    CASE
        WHEN purchase_amount = 0          THEN 'No Purchase'
        WHEN purchase_amount < 20         THEN '$1-$19'
        WHEN purchase_amount < 50         THEN '$20-$49'
        WHEN purchase_amount < 100        THEN '$50-$99'
        ELSE '$100+'
    END                                              AS revenue_bucket,
    group_name,
    COUNT(*)                                         AS user_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (PARTITION BY group_name), 2) AS pct_of_group
FROM ab_testing_data
GROUP BY revenue_bucket, group_name
ORDER BY revenue_bucket, group_name;


-- ============================================================
-- SECTION 6: FUNNEL & ENGAGEMENT ANALYSIS
-- ============================================================

-- Q26. Average session duration and pages visited by group and conversion status
SELECT
    group_name,
    converted,
    COUNT(*)                                         AS users,
    ROUND(AVG(session_duration), 2)                  AS avg_session_min,
    ROUND(AVG(pages_visited), 2)                     AS avg_pages
FROM ab_testing_data
GROUP BY group_name, converted
ORDER BY group_name, converted;

-- Q27. CVR by pages visited bucket
SELECT
    CASE
        WHEN pages_visited <= 2  THEN '1-2 pages'
        WHEN pages_visited <= 5  THEN '3-5 pages'
        WHEN pages_visited <= 8  THEN '6-8 pages'
        ELSE '9+ pages'
    END                                              AS pages_bucket,
    group_name,
    COUNT(*)                                         AS users,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct
FROM ab_testing_data
GROUP BY pages_bucket, group_name
ORDER BY pages_bucket, group_name;

-- Q28. Correlation proxy: avg pages for converted vs not-converted
SELECT
    group_name,
    ROUND(AVG(CASE WHEN converted=1 THEN pages_visited END), 2) AS avg_pages_converted,
    ROUND(AVG(CASE WHEN converted=0 THEN pages_visited END), 2) AS avg_pages_not_converted,
    ROUND(AVG(CASE WHEN converted=1 THEN session_duration END), 2) AS avg_session_converted,
    ROUND(AVG(CASE WHEN converted=0 THEN session_duration END), 2) AS avg_session_not_converted
FROM ab_testing_data
GROUP BY group_name;


-- ============================================================
-- SECTION 7: TIME-BASED ANALYSIS
-- ============================================================

-- Q29. Daily conversion rate by group (last 30 days)
SELECT
    DATE(timestamp)                                  AS event_date,
    group_name,
    COUNT(*)                                         AS daily_users,
    SUM(converted)                                   AS daily_conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS daily_cvr_pct
FROM ab_testing_data
GROUP BY DATE(timestamp), group_name
ORDER BY event_date DESC
LIMIT 60;

-- Q30. Weekly conversion rate by group
SELECT
    -- PostgreSQL: DATE_TRUNC('week', timestamp)
    -- MySQL: DATE_FORMAT(timestamp, '%Y-%u')
    -- SQLite: strftime('%Y-%W', timestamp)
    STRFTIME('%Y-%W', timestamp)                     AS week_number,
    group_name,
    COUNT(*)                                         AS weekly_users,
    SUM(converted)                                   AS weekly_conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS weekly_cvr_pct
FROM ab_testing_data
GROUP BY week_number, group_name
ORDER BY week_number, group_name;

-- Q31. Hour-of-day conversion rate (engagement timing)
SELECT
    CAST(STRFTIME('%H', timestamp) AS INTEGER)       AS hour_of_day,
    group_name,
    COUNT(*)                                         AS users,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct
FROM ab_testing_data
GROUP BY hour_of_day, group_name
ORDER BY hour_of_day, group_name;


-- ============================================================
-- SECTION 8: ADVANCED / WINDOW FUNCTION QUERIES
-- ============================================================

-- Q32. Running cumulative conversion rate over time (treatment group)
SELECT
    DATE(timestamp)                                  AS event_date,
    SUM(SUM(converted)) OVER (ORDER BY DATE(timestamp)) AS cum_conversions,
    SUM(COUNT(*))        OVER (ORDER BY DATE(timestamp)) AS cum_users,
    ROUND(
        SUM(SUM(converted)) OVER (ORDER BY DATE(timestamp)) * 100.0
      / SUM(COUNT(*))        OVER (ORDER BY DATE(timestamp))
    , 4)                                             AS cumulative_cvr_pct
FROM ab_testing_data
WHERE group_name = 'treatment'
GROUP BY DATE(timestamp)
ORDER BY event_date;

-- Q33. NTILE: rank users into 4 quartiles by session duration, compare CVR
SELECT
    session_quartile,
    group_name,
    COUNT(*)                                         AS users,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct
FROM (
    SELECT
        converted,
        group_name,
        NTILE(4) OVER (ORDER BY session_duration)    AS session_quartile
    FROM ab_testing_data
) ranked
GROUP BY session_quartile, group_name
ORDER BY session_quartile, group_name;

-- Q34. DENSE_RANK: rank locations by treatment CVR
SELECT
    location,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)      AS cvr_pct,
    DENSE_RANK() OVER (ORDER BY SUM(converted) * 1.0 / COUNT(*) DESC) AS cvr_rank
FROM ab_testing_data
WHERE group_name = 'treatment'
GROUP BY location;

-- Q35. LAG: day-over-day CVR change for treatment group
SELECT
    event_date,
    daily_cvr,
    LAG(daily_cvr) OVER (ORDER BY event_date)        AS prev_day_cvr,
    ROUND(daily_cvr - LAG(daily_cvr) OVER (ORDER BY event_date), 4) AS cvr_change
FROM (
    SELECT
        DATE(timestamp)                              AS event_date,
        ROUND(SUM(converted) * 100.0 / COUNT(*), 4) AS daily_cvr
    FROM ab_testing_data
    WHERE group_name = 'treatment'
    GROUP BY DATE(timestamp)
) daily_data
ORDER BY event_date;

-- Q36. PERCENT_RANK: find what percentile each user's purchase_amount is in
SELECT
    user_id,
    group_name,
    purchase_amount,
    ROUND(PERCENT_RANK() OVER (PARTITION BY group_name ORDER BY purchase_amount) * 100, 2) AS percentile
FROM ab_testing_data
WHERE purchase_amount > 0
ORDER BY group_name, percentile DESC
LIMIT 20;

-- Q37. First and last conversion timestamp per group (FIRST_VALUE / LAST_VALUE)
SELECT
    group_name,
    MIN(timestamp) AS first_event,
    MAX(timestamp) AS last_event,
    COUNT(DISTINCT DATE(timestamp)) AS active_days
FROM ab_testing_data
WHERE converted = 1
GROUP BY group_name;


-- ============================================================
-- SECTION 9: STORED PROCEDURE / REUSABLE ANALYSIS
-- ============================================================

-- Q38. Full A/B summary report in one query
SELECT
    group_name,
    COUNT(*)                                                  AS total_users,
    SUM(converted)                                            AS conversions,
    ROUND(SUM(converted) * 100.0 / COUNT(*), 4)               AS cvr_pct,
    ROUND(AVG(purchase_amount), 4)                            AS avg_revenue_per_user,
    ROUND(SUM(purchase_amount), 2)                            AS total_revenue,
    ROUND(AVG(session_duration), 2)                           AS avg_session_min,
    ROUND(AVG(pages_visited), 2)                              AS avg_pages_visited,
    ROUND(AVG(age), 1)                                        AS avg_age,
    SUM(CASE WHEN device_type='Mobile'  THEN 1 ELSE 0 END)    AS mobile_users,
    SUM(CASE WHEN device_type='Desktop' THEN 1 ELSE 0 END)    AS desktop_users,
    SUM(CASE WHEN device_type='Tablet'  THEN 1 ELSE 0 END)    AS tablet_users
FROM ab_testing_data
GROUP BY group_name;

-- Q39. Statistical significance helper: observed vs expected conversions
WITH totals AS (
    SELECT
        SUM(converted)                      AS total_conversions,
        COUNT(*)                            AS grand_total,
        SUM(converted) * 1.0 / COUNT(*)    AS overall_cvr
    FROM ab_testing_data
),
by_group AS (
    SELECT
        group_name,
        COUNT(*)       AS n,
        SUM(converted) AS observed_conv
    FROM ab_testing_data
    GROUP BY group_name
)
SELECT
    bg.group_name,
    bg.n,
    bg.observed_conv,
    ROUND(bg.n * t.overall_cvr, 2)               AS expected_conv,
    ROUND(bg.observed_conv - bg.n * t.overall_cvr, 2) AS chi_sq_component_numerator
FROM by_group bg, totals t;
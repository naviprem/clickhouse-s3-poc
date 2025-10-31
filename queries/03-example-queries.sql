-- Example queries demonstrating ClickHouse as compute-only engine
-- All data is stored in S3 (MinIO) and queried on-demand

-- ====================
-- Basic Queries
-- ====================

-- Count total events
SELECT count() AS total_events
FROM poc.events_s3;

-- Count events by type
SELECT
    event_type,
    count() AS event_count,
    round(count() * 100.0 / sum(count()) OVER (), 2) AS percentage
FROM poc.events_s3
GROUP BY event_type
ORDER BY event_count DESC;

-- ====================
-- Time-based Analysis
-- ====================

-- Events per day
SELECT
    toDate(event_time) AS date,
    count() AS events,
    uniq(user_id) AS unique_users
FROM poc.events_s3
GROUP BY date
ORDER BY date DESC
LIMIT 30;

-- Events by hour of day
SELECT
    toHour(event_time) AS hour,
    count() AS events,
    round(avg(toUInt32(JSONExtractString(properties, 'value'))), 2) AS avg_value
FROM poc.events_s3
GROUP BY hour
ORDER BY hour;

-- ====================
-- User Analysis
-- ====================

-- Top 10 most active users
SELECT
    user_id,
    count() AS total_events,
    uniq(event_type) AS unique_event_types,
    min(event_time) AS first_seen,
    max(event_time) AS last_seen
FROM poc.events_s3
GROUP BY user_id
ORDER BY total_events DESC
LIMIT 10;

-- User activity funnel
SELECT
    user_id,
    countIf(event_type = 'page_view') AS page_views,
    countIf(event_type = 'add_to_cart') AS add_to_carts,
    countIf(event_type = 'purchase') AS purchases,
    round(purchases * 100.0 / nullIf(page_views, 0), 2) AS conversion_rate
FROM poc.events_s3
GROUP BY user_id
HAVING page_views > 0
ORDER BY purchases DESC
LIMIT 20;

-- ====================
-- Activity Analysis
-- ====================

-- Activity summary by type
SELECT
    activity_type,
    count() AS total_activities,
    uniq(user_id) AS unique_users,
    round(avg(duration_seconds), 2) AS avg_duration_sec,
    round(sum(duration_seconds) / 3600, 2) AS total_hours
FROM poc.user_activities_s3
GROUP BY activity_type
ORDER BY total_activities DESC;

-- Daily activity trends
SELECT
    activity_date,
    count() AS activities,
    uniq(user_id) AS active_users,
    round(sum(duration_seconds) / 3600, 2) AS total_hours
FROM poc.user_activities_s3
GROUP BY activity_date
ORDER BY activity_date DESC
LIMIT 30;

-- ====================
-- Complex Aggregations
-- ====================

-- Combined events and activities per user
SELECT
    e.user_id,
    count(DISTINCT e.event_id) AS total_events,
    count(DISTINCT a.activity_id) AS total_activities,
    uniq(e.event_type) AS event_types,
    uniq(a.activity_type) AS activity_types,
    max(e.event_time) AS last_event,
    max(a.created_at) AS last_activity
FROM poc.events_s3 e
LEFT JOIN poc.user_activities_s3 a ON e.user_id = a.user_id
GROUP BY e.user_id
ORDER BY total_events DESC
LIMIT 20;

-- Cohort analysis - users by signup month
SELECT
    toStartOfMonth(min(event_time)) AS cohort_month,
    count(DISTINCT user_id) AS users,
    round(avg(event_count), 2) AS avg_events_per_user
FROM (
    SELECT
        user_id,
        event_time,
        count() OVER (PARTITION BY user_id) AS event_count
    FROM poc.events_s3
)
GROUP BY cohort_month
ORDER BY cohort_month DESC;

-- ====================
-- Performance Testing
-- ====================

-- Large aggregation query (tests S3 read performance)
SELECT
    toStartOfHour(event_time) AS hour,
    event_type,
    count() AS events,
    uniq(user_id) AS unique_users,
    round(avg(toUInt32(JSONExtractString(properties, 'value'))), 2) AS avg_value,
    quantile(0.5)(toUInt32(JSONExtractString(properties, 'value'))) AS median_value,
    quantile(0.95)(toUInt32(JSONExtractString(properties, 'value'))) AS p95_value
FROM poc.events_s3
WHERE event_time >= now() - INTERVAL 30 DAY
GROUP BY hour, event_type
ORDER BY hour DESC, events DESC
LIMIT 100;

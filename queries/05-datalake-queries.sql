-- Data Lake Queries - Demonstrating ClickHouse querying Parquet files in S3
-- These queries read directly from partitioned parquet files stored in MinIO

-- ====================
-- Basic Data Lake Queries
-- ====================

-- Count total events from parquet files in S3
SELECT 'Total Events in Data Lake:' as metric, count() as value
FROM poc.events_datalake;

-- Count events by type (reading from S3 parquet)
SELECT
    event_type,
    count() AS event_count,
    round(count() * 100.0 / sum(count()) OVER (), 2) AS percentage
FROM poc.events_datalake
GROUP BY event_type
ORDER BY event_count DESC;

-- ====================
-- Partition Pruning Demonstration
-- ====================

-- Query specific date range (should read only relevant partitions)
SELECT
    toDate(event_time) as date,
    event_type,
    count() as events,
    uniq(user_id) as unique_users
FROM poc.events_datalake
WHERE toDate(event_time) >= today() - INTERVAL 30 DAY
GROUP BY date, event_type
ORDER BY date DESC, events DESC
LIMIT 20;

-- ====================
-- User Activities from Data Lake
-- ====================

-- Activity summary by type
SELECT
    activity_type,
    count() as total_activities,
    uniq(user_id) as unique_users,
    round(avg(duration_seconds), 2) as avg_duration_sec,
    quantile(0.5)(duration_seconds) as median_duration_sec,
    quantile(0.95)(duration_seconds) as p95_duration_sec
FROM poc.user_activities_datalake
GROUP BY activity_type
ORDER BY total_activities DESC;

-- Daily activity trends
SELECT
    activity_date,
    count() as activities,
    uniq(user_id) as active_users,
    round(sum(duration_seconds) / 3600, 2) as total_hours
FROM poc.user_activities_datalake
GROUP BY activity_date
ORDER BY activity_date DESC
LIMIT 30;

-- Device breakdown
SELECT
    device,
    count() as sessions,
    uniq(user_id) as users,
    round(avg(duration_seconds) / 60, 2) as avg_minutes
FROM poc.user_activities_datalake
GROUP BY device
ORDER BY sessions DESC;

-- ====================
-- User Stats from Data Lake
-- ====================

-- User status distribution
SELECT
    status,
    count() as user_count,
    round(avg(total_events), 2) as avg_events,
    round(avg(total_activities), 2) as avg_activities,
    round(avg(avg_session_duration) / 60, 2) as avg_session_minutes
FROM poc.user_stats_datalake
GROUP BY status
ORDER BY user_count DESC;

-- Top users by activity
SELECT
    user_id,
    total_events,
    total_activities,
    round(avg_session_duration / 60, 2) as avg_session_minutes,
    status,
    dateDiff('day', last_active, now()) as days_since_active
FROM poc.user_stats_datalake
ORDER BY total_events DESC
LIMIT 10;

-- ====================
-- Join Across Data Lake Tables
-- ====================

-- User behavior: events + activities
SELECT
    u.user_id,
    u.status,
    count(DISTINCT e.event_id) as events_count,
    count(DISTINCT a.activity_id) as activities_count,
    uniq(e.event_type) as event_variety,
    uniq(a.activity_type) as activity_variety
FROM poc.user_stats_datalake u
LEFT JOIN poc.events_datalake e ON u.user_id = e.user_id
LEFT JOIN poc.user_activities_datalake a ON u.user_id = a.user_id
WHERE u.status = 'active'
GROUP BY u.user_id, u.status
ORDER BY events_count DESC
LIMIT 20;

-- ====================
-- Advanced Analytics
-- ====================

-- Cohort analysis by first event month
SELECT
    toStartOfMonth(min_event_time) as cohort_month,
    count(DISTINCT user_id) as users,
    round(avg(total_events), 2) as avg_events_per_user,
    round(avg(lifetime_value), 2) as avg_lifetime_value
FROM (
    SELECT
        user_id,
        min(event_time) as min_event_time,
        count() as total_events,
        sum(value) as lifetime_value
    FROM poc.events_datalake
    GROUP BY user_id
)
GROUP BY cohort_month
ORDER BY cohort_month DESC;

-- Event funnel analysis
SELECT
    event_type,
    count() as occurrences,
    uniq(user_id) as unique_users,
    round(avg(value), 2) as avg_value,
    sum(value) as total_value
FROM poc.events_datalake
WHERE event_type IN ('page_view', 'click', 'add_to_cart', 'purchase')
GROUP BY event_type
ORDER BY
    CASE event_type
        WHEN 'page_view' THEN 1
        WHEN 'click' THEN 2
        WHEN 'add_to_cart' THEN 3
        WHEN 'purchase' THEN 4
    END;

-- ====================
-- Performance: Partition-aware Query
-- ====================

-- Query using partition columns (year, month, day) for better performance
-- This should scan fewer partitions
WITH recent_dates AS (
    SELECT today() - number as d
    FROM numbers(7)
)
SELECT
    toDate(event_time) as date,
    count() as events,
    uniq(user_id) as users,
    round(avg(value), 2) as avg_value
FROM poc.events_datalake
WHERE toDate(event_time) IN (SELECT d FROM recent_dates)
GROUP BY date
ORDER BY date DESC;

-- ====================
-- Data Lake Metadata
-- ====================

-- Show data lake table information
SELECT
    database,
    name,
    engine,
    create_table_query
FROM system.tables
WHERE database = 'poc' AND name LIKE '%datalake%'
FORMAT Vertical;

-- Estimated data sizes (this reads metadata, not full data)
SELECT
    'events_datalake' as table_name,
    'Parquet files in S3' as storage,
    'Partitioned by year/month/day' as partitioning
UNION ALL
SELECT
    'user_activities_datalake' as table_name,
    'Parquet files in S3' as storage,
    'Partitioned by year/month' as partitioning
UNION ALL
SELECT
    'user_stats_datalake' as table_name,
    'Parquet files in S3' as storage,
    'No partitioning' as partitioning;

-- ====================
-- Data Quality Checks
-- ====================

-- Check for nulls and data quality
SELECT
    'events_datalake' as table,
    count() as total_rows,
    countIf(event_id = '') as null_event_ids,
    countIf(user_id = 0) as null_user_ids,
    min(event_time) as earliest_event,
    max(event_time) as latest_event
FROM poc.events_datalake;

SELECT
    'user_activities_datalake' as table,
    count() as total_rows,
    countIf(activity_id = '') as null_activity_ids,
    min(activity_date) as earliest_date,
    max(activity_date) as latest_date
FROM poc.user_activities_datalake;

-- Create database for the PoC
CREATE DATABASE IF NOT EXISTS poc;

-- Example 1: Simple table with S3 storage policy
CREATE TABLE IF NOT EXISTS poc.events_s3
(
    event_id UUID,
    event_time DateTime,
    event_type String,
    user_id UInt64,
    properties String,
    created_at DateTime DEFAULT now()
)
ENGINE = MergeTree()
ORDER BY (event_time, event_id)
PARTITION BY toYYYYMM(event_time)
SETTINGS storage_policy = 's3_main';

-- Example 2: Table with more complex schema on S3
CREATE TABLE IF NOT EXISTS poc.user_activities_s3
(
    activity_id UUID,
    user_id UInt64,
    activity_date Date,
    activity_type LowCardinality(String),
    duration_seconds UInt32,
    metadata Map(String, String),
    created_at DateTime DEFAULT now()
)
ENGINE = MergeTree()
ORDER BY (activity_date, user_id, activity_id)
PARTITION BY toYYYYMM(activity_date)
SETTINGS storage_policy = 's3_main';

-- Example 3: Aggregating MergeTree with S3 storage
CREATE TABLE IF NOT EXISTS poc.user_stats_s3
(
    user_id UInt64,
    date Date,
    total_events SimpleAggregateFunction(sum, UInt64),
    unique_event_types AggregateFunction(uniq, String),
    last_seen SimpleAggregateFunction(max, DateTime)
)
ENGINE = AggregatingMergeTree()
ORDER BY (date, user_id)
PARTITION BY toYYYYMM(date)
SETTINGS storage_policy = 's3_main';

-- Show created tables
SHOW TABLES FROM poc;

-- Create Data Lake tables that read Parquet files from S3/MinIO
-- These tables use the S3 table engine to query partitioned parquet files

-- =============================================================================
-- Option 1: External S3 Tables (Read-only, directly from S3)
-- =============================================================================

-- Events table reading from partitioned parquet in S3
-- Partition structure: year=YYYY/month=MM/day=DD/
CREATE TABLE IF NOT EXISTS poc.events_datalake
(
    event_id String,
    event_time DateTime,
    event_type String,
    user_id UInt64,
    value UInt32,
    source String
)
ENGINE = S3('http://minio:9000/clickhouse-data/datalake/events/**/*.parquet', 'minioadmin', 'minioadmin123', 'Parquet')
SETTINGS input_format_parquet_import_nested = 1;

-- User activities table reading from partitioned parquet
-- Partition structure: year=YYYY/month=MM/
CREATE TABLE IF NOT EXISTS poc.user_activities_datalake
(
    activity_id String,
    user_id UInt64,
    activity_date Date,
    activity_type String,
    duration_seconds UInt32,
    device String,
    app_version String
)
ENGINE = S3('http://minio:9000/clickhouse-data/datalake/user_activities/**/*.parquet', 'minioadmin', 'minioadmin123', 'Parquet')
SETTINGS input_format_parquet_import_nested = 1;

-- User stats table (non-partitioned)
CREATE TABLE IF NOT EXISTS poc.user_stats_datalake
(
    user_id UInt64,
    total_events UInt32,
    total_activities UInt32,
    avg_session_duration Float64,
    last_active DateTime,
    status String
)
ENGINE = S3('http://minio:9000/clickhouse-data/datalake/user_stats/*.parquet', 'minioadmin', 'minioadmin123', 'Parquet')
SETTINGS input_format_parquet_import_nested = 1;

-- =============================================================================
-- Option 2: Materialized Views on top of S3 data (for better performance)
-- =============================================================================

-- Create a MergeTree table backed by S3 for better query performance
CREATE TABLE IF NOT EXISTS poc.events_materialized
(
    event_id UUID,
    event_time DateTime,
    event_type LowCardinality(String),
    user_id UInt64,
    value UInt32,
    source LowCardinality(String),
    event_date Date MATERIALIZED toDate(event_time)
)
ENGINE = MergeTree()
PARTITION BY toYYYYMM(event_date)
ORDER BY (event_date, user_id, event_time)
SETTINGS storage_policy = 's3_main';

-- =============================================================================
-- Option 3: Hive-style partitioned table
-- =============================================================================

-- Create table with hive-style partitioning awareness
CREATE TABLE IF NOT EXISTS poc.events_partitioned_view
(
    event_id String,
    event_time DateTime,
    event_type String,
    user_id UInt64,
    value UInt32,
    source String,
    year UInt16,
    month UInt8,
    day UInt8
)
ENGINE = S3('http://minio:9000/clickhouse-data/datalake/events/year={year}/month={month:02d}/day={day:02d}/*.parquet', 'minioadmin', 'minioadmin123', 'Parquet')
SETTINGS input_format_parquet_import_nested = 1;

-- =============================================================================
-- Show created tables
-- =============================================================================
SELECT 'Data Lake Tables Created:' as message;

SELECT name, engine
FROM system.tables
WHERE database = 'poc' AND (name LIKE '%datalake%' OR name LIKE '%materialized%' OR name LIKE '%partitioned%')
ORDER BY name;

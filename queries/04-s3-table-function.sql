-- Using S3 Table Functions to query data directly from S3 without creating tables
-- This demonstrates true compute-only querying

-- Query CSV file from S3/MinIO using s3 table function
SELECT *
FROM s3(
    'http://minio:9000/clickhouse-data/raw-data/events.csv',
    'minioadmin',
    'minioadmin123',
    'CSV',
    'event_id String, event_time DateTime, event_type String, user_id UInt64, properties String'
)
LIMIT 10;

-- Aggregate directly from S3 file
SELECT
    event_type,
    count() AS count
FROM s3(
    'http://minio:9000/clickhouse-data/raw-data/events.csv',
    'minioadmin',
    'minioadmin123',
    'CSV',
    'event_id String, event_time DateTime, event_type String, user_id UInt64, properties String'
)
GROUP BY event_type
ORDER BY count DESC;

-- Using s3Cluster for distributed querying (if you have a cluster)
-- SELECT *
-- FROM s3Cluster(
--     'default_cluster',
--     'http://minio:9000/clickhouse-data/raw-data/*.csv',
--     'minioadmin',
--     'minioadmin123',
--     'CSV'
-- )
-- LIMIT 10;

-- Insert data into S3 table from another source
-- INSERT INTO FUNCTION s3(
--     'http://minio:9000/clickhouse-data/exports/events_export.csv',
--     'minioadmin',
--     'minioadmin123',
--     'CSV'
-- )
-- SELECT * FROM poc.events_s3
-- WHERE event_time >= today() - INTERVAL 7 DAY;

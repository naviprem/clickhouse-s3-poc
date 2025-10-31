-- Populate Data Lake with Parquet files by reading existing CSV data and writing to S3
-- This demonstrates writing Parquet files from ClickHouse to S3 in a data lake structure

-- Write events to S3 in Parquet format (single file for demo)
INSERT INTO FUNCTION s3(
    'http://minio:9000/clickhouse-data/datalake2/events/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
SELECT
    toString(event_id) as event_id,
    event_time,
    event_type,
    user_id,
    toUInt32(JSONExtractString(properties, 'value')) as value,
    JSONExtractString(properties, 'source') as source
FROM poc.events_s3
LIMIT 10000;

-- Create table to read from this parquet file
CREATE OR REPLACE TABLE poc.events_datalake2
(
    event_id String,
    event_time DateTime,
    event_type String,
    user_id UInt64,
    value UInt32,
    source String
)
ENGINE = S3('http://minio:9000/clickhouse-data/datalake2/events/events.parquet', 'minioadmin', 'minioadmin123', 'Parquet');

-- Test query
SELECT 'Events written to data lake:' as message, count() as count FROM poc.events_datalake2;
SELECT 'Sample data:' as message;
SELECT * FROM poc.events_datalake2 LIMIT 5;

-- Write partitioned by date
INSERT INTO FUNCTION s3(
    'http://minio:9000/clickhouse-data/datalake2/events_partitioned/year={_partition_id}/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
SELECT
    toString(event_id) as event_id,
    event_time,
    event_type,
    user_id,
    toUInt32(JSONExtractString(properties, 'value')) as value,
    JSONExtractString(properties, 'source') as source,
    toYear(event_time) as _partition_id
FROM poc.events_s3
LIMIT 10000;

SELECT 'Partitioned events written!' as message;

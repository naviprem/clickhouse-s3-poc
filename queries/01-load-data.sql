-- Load data from CSV files into S3-backed tables
-- These queries demonstrate loading data that will be stored in MinIO S3

-- Load events data
INSERT INTO poc.events_s3 (event_id, event_time, event_type, user_id, properties)
SELECT
    toUUID(event_id),
    parseDateTime(event_time, '%Y-%m-%d %H:%M:%S'),
    event_type,
    user_id,
    properties
FROM input('event_id String, event_time String, event_type String, user_id UInt64, properties String')
FORMAT CSV;

-- Load user activities data
INSERT INTO poc.user_activities_s3 (activity_id, user_id, activity_date, activity_type, duration_seconds, metadata)
SELECT
    toUUID(activity_id),
    user_id,
    parseDate(activity_date, '%Y-%m-%d'),
    activity_type,
    duration_seconds,
    cast(metadata, 'Map(String, String)')
FROM input('activity_id String, user_id UInt64, activity_date String, activity_type String, duration_seconds UInt32, metadata String')
FORMAT CSV;

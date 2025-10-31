-- Verify that data is stored in S3
-- These queries help confirm the compute-only model

-- Check storage policy for tables
SELECT
    database,
    name,
    engine,
    storage_policy
FROM system.tables
WHERE database = 'poc'
ORDER BY name;

-- Check disk usage and verify S3 storage
SELECT
    database,
    table,
    disk_name,
    path,
    formatReadableSize(sum(bytes_on_disk)) AS size,
    sum(rows) AS rows,
    count() AS parts
FROM system.parts
WHERE database = 'poc' AND active = 1
GROUP BY database, table, disk_name, path
ORDER BY table, disk_name;

-- Detailed parts information
SELECT
    table,
    partition,
    name,
    disk_name,
    formatReadableSize(bytes_on_disk) AS size,
    rows,
    modification_time
FROM system.parts
WHERE database = 'poc' AND active = 1
ORDER BY table, modification_time DESC
LIMIT 20;

-- Check S3 disk configuration
SELECT
    name,
    path,
    formatReadableSize(free_space) AS free_space,
    formatReadableSize(total_space) AS total_space,
    formatReadableSize(keep_free_space) AS keep_free_space
FROM system.disks
WHERE name LIKE '%s3%';

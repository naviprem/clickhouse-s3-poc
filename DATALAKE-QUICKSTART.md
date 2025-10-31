# Data Lake Quick Start (5 Minutes)

## Prerequisites
- Docker and ClickHouse already running (from main PoC)
- Existing data in `poc.events_s3` table

## Step 1: Write Parquet to S3 Data Lake

```bash
docker exec -i clickhouse clickhouse-client --password=clickhouse123 << 'EOF'
-- Write data to S3 in Parquet format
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
    'web' as source
FROM poc.events_s3
LIMIT 10000;
EOF
```

## Step 2: Create Data Lake Table

```bash
docker exec -i clickhouse clickhouse-client --password=clickhouse123 << 'EOF'
CREATE OR REPLACE TABLE poc.events_datalake2
(
    event_id String,
    event_time DateTime,
    event_type String,
    user_id UInt64,
    value UInt32,
    source String
)
ENGINE = S3(
    'http://minio:9000/clickhouse-data/datalake2/events/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
);
EOF
```

## Step 3: Query Data Lake

```bash
# Count events
docker exec clickhouse clickhouse-client --password=clickhouse123 \
  --query="SELECT count() FROM poc.events_datalake2"

# Group by event type
docker exec clickhouse clickhouse-client --password=clickhouse123 \
  --query="SELECT event_type, count() as cnt FROM poc.events_datalake2 GROUP BY event_type ORDER BY cnt DESC"

# Sample rows
docker exec clickhouse clickhouse-client --password=clickhouse123 \
  --query="SELECT * FROM poc.events_datalake2 LIMIT 5" \
  --format=PrettyCompact
```

## Step 4: Verify Files in MinIO

```bash
# List parquet files
docker exec minio-init mc ls minio/clickhouse-data/datalake2/events/

# Check file size
docker exec minio sh -c "ls -lh /data/clickhouse-data/datalake2/events/"
```

## Step 5: Query Without Table (Ad-hoc)

```bash
docker exec clickhouse clickhouse-client --password=clickhouse123 \
  --query="SELECT event_type, count() FROM s3(
    'http://minio:9000/clickhouse-data/datalake2/events/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
  ) GROUP BY event_type"
```

## Step 6: Write Partitioned Data

```bash
docker exec -i clickhouse clickhouse-client --password=clickhouse123 << 'EOF'
-- Write with year partitioning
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
    'web' as source,
    toYear(event_time) as _partition_id
FROM poc.events_s3
LIMIT 10000;
EOF
```

## Expected Results

### File Created
```
$ docker exec minio-init mc ls minio/clickhouse-data/datalake2/events/
[DATE] 331KiB events.parquet
```

### Query Result
```
$ SELECT event_type, count() FROM poc.events_datalake2 GROUP BY event_type
click        1314
purchase     1290
logout       1265
login        1242
...
```

## Cleanup

```bash
# Drop data lake tables
docker exec clickhouse clickhouse-client --password=clickhouse123 \
  --query="DROP TABLE IF EXISTS poc.events_datalake2"

# Remove parquet files from MinIO
docker exec minio-init mc rm --recursive --force minio/clickhouse-data/datalake2/
```

## What's Happening?

1. **Write**: ClickHouse reads from MergeTree, writes Parquet to S3
2. **Store**: MinIO stores Parquet files in S3-compatible storage
3. **Read**: ClickHouse queries Parquet directly from S3 (no data duplication)
4. **Benefit**: Open format, cost-effective, multi-engine compatible

## Architecture

```
┌──────────────┐
│ ClickHouse   │
│  (Compute)   │
└───┬──────────┘
    │
    │ Reads Parquet
    ▼
┌──────────────────────┐
│ MinIO (S3 Storage)   │
│  datalake2/          │
│    events/           │
│      events.parquet  │
└──────────────────────┘
```

## Next Steps

- See [DATALAKE.md](DATALAKE.md) for complete documentation
- See [queries/05-datalake-queries.sql](queries/05-datalake-queries.sql) for more query examples
- See [DATALAKE-SUCCESS.md](DATALAKE-SUCCESS.md) for detailed results

## Troubleshooting

**No data returned?**
- Check file exists: `docker exec minio-init mc ls minio/clickhouse-data/datalake2/events/`
- Verify permissions: `docker exec minio-init mc anonymous set download minio/clickhouse-data`

**Query too slow?**
- Use partitioned tables for better performance
- Consider MergeTree for frequently queried data
- Enable ClickHouse cache for S3 data

**File not found (404)?**
- Ensure files written via S3 API (not direct filesystem copy)
- Use `INSERT INTO FUNCTION s3()` to write files

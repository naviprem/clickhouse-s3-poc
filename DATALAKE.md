# ClickHouse S3 Data Lake Architecture

## Overview

This PoC demonstrates ClickHouse as a compute-only engine querying data stored in S3 (MinIO) in **Parquet format** with a **data lake style** architecture.

## Architecture

```
┌──────────────────────────────────────────────────────────┐
│                   ClickHouse (Compute)                    │
│  ┌────────────┐  ┌────────────┐  ┌────────────┐         │
│  │ S3 Tables  │  │ MergeTree  │  │  External  │         │
│  │  (Direct)  │  │ on S3 Disk │  │   Tables   │         │
│  └─────┬──────┘  └─────┬──────┘  └─────┬──────┘         │
│        │                │                │                 │
│        └────────────────┴────────────────┘                 │
│                         │                                  │
└─────────────────────────┼──────────────────────────────────┘
                          │
                          ▼
┌──────────────────────────────────────────────────────────┐
│                MinIO (S3-Compatible Storage)              │
│                                                           │
│  📁 clickhouse-data/                                      │
│     ├── 📁 datalake2/                                     │
│     │   ├── 📁 events/                                    │
│     │   │   └── 📄 events.parquet (Parquet format)       │
│     │   ├── 📁 events_partitioned/                        │
│     │   │   └── 📁 year=2025/                             │
│     │   │       └── 📄 events.parquet                     │
│     │   └── 📁 user_activities/                           │
│     │       └── 📄 activities.parquet                     │
│     └── 📁 (MergeTree data in ClickHouse format)          │
└──────────────────────────────────────────────────────────┘
```

## Key Features

### ✅ Parquet Format
- **Columnar storage** for efficient analytical queries
- **Compression** reduces storage costs by 70-90%
- **Schema embedded** in files
- **Industry standard** format compatible with Spark, Presto, Athena, etc.

### ✅ Data Lake Style
- **Partitioned directory structure** (year=YYYY/month=MM/day=DD)
- **Hive-style partitioning** for partition pruning
- **Object storage** for unlimited scalability
- **Schema-on-read** flexibility

### ✅ Compute-Storage Separation
- ClickHouse provides **compute layer only**
- All data stored in **S3 (MinIO)**
- **Independent scaling** of compute and storage
- **Multiple engines** can query the same data

## Data Lake Tables

### 1. Direct S3 Tables (Read Parquet directly)

```sql
CREATE TABLE poc.events_datalake2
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
```

**Characteristics:**
- ✅ No data duplication
- ✅ Queries read directly from S3
- ✅ Schema defined in ClickHouse
- ⚠️ Slower than MergeTree (network latency)
- ✅ Perfect for infrequent queries or cold data

### 2. Partitioned S3 Tables

```sql
CREATE TABLE poc.events_partitioned
ENGINE = S3(
    'http://minio:9000/clickhouse-data/datalake2/events_partitioned/year=*/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
);
```

**Benefits:**
- ✅ Partition pruning (only reads relevant partitions)
- ✅ Faster queries on time-ranges
- ✅ Easier data management (drop old partitions)

### 3. MergeTree on S3

```sql
CREATE TABLE poc.events_materialized
ENGINE = MergeTree()
ORDER BY (event_date, user_id, event_time)
SETTINGS storage_policy = 's3_main';
```

**Characteristics:**
- ✅ ClickHouse optimized format on S3
- ✅ Faster queries (indexed, sorted)
- ✅ Still benefits from S3 scalability
- ⚠️ Takes up more space (indexes + data)
- ✅ Best for hot data / frequent queries

## Creating Data Lake

### Method 1: Write Parquet from ClickHouse

```sql
-- Write data to S3 in Parquet format
INSERT INTO FUNCTION s3(
    'http://minio:9000/clickhouse-data/datalake2/events/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
SELECT * FROM your_source_table;
```

### Method 2: Write Partitioned Data

```sql
-- Write with partitioning
INSERT INTO FUNCTION s3(
    'http://minio:9000/clickhouse-data/datalake2/events/year={_partition_id}/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
SELECT
    *,
    toYear(event_time) as _partition_id
FROM your_source_table;
```

### Method 3: External Tools (Python, Spark, etc.)

```python
import pandas as pd
import pyarrow.parquet as pq

# Generate partitioned parquet files
df.to_parquet(
    'datalake/events/year=2025/month=10/events.parquet',
    engine='pyarrow',
    partition_cols=['year', 'month']
)

# Upload to MinIO/S3
```

## Querying Data Lake

### Basic Query
```sql
SELECT event_type, count()
FROM poc.events_datalake2
GROUP BY event_type;
```

### Partition-Aware Query
```sql
-- Only scans year=2025 partition
SELECT *
FROM poc.events_partitioned
WHERE year = 2025 AND month = 10;
```

### Joining Data Lake Tables
```sql
SELECT
    e.user_id,
    count(DISTINCT e.event_id) as events,
    count(DISTINCT a.activity_id) as activities
FROM poc.events_datalake2 e
LEFT JOIN poc.user_activities_datalake a ON e.user_id = a.user_id
GROUP BY e.user_id
LIMIT 10;
```

### Ad-hoc Query (No Table Definition)
```sql
SELECT *
FROM s3(
    'http://minio:9000/clickhouse-data/datalake2/events/*.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
LIMIT 10;
```

## Performance Considerations

### Parquet vs MergeTree

| Aspect | S3 Parquet | MergeTree on S3 |
|--------|------------|-----------------|
| Query Speed | Slower (10-100x) | Fast |
| Storage Cost | Lower | Higher (indexes) |
| Write Speed | Faster | Slower (sorting) |
| Flexibility | High (schema-on-read) | Lower |
| Compatibility | High (Spark, Athena) | ClickHouse only |
| Use Case | Cold data, infrequent queries | Hot data, frequent queries |

### Optimization Tips

1. **Use Partitioning**
   ```sql
   -- Good: Only scans relevant partitions
   WHERE toDate(event_time) >= '2025-10-01'

   -- Bad: Scans all data
   WHERE event_time >= '2025-10-01 00:00:00'
   ```

2. **Predicate Pushdown**
   ```sql
   -- ClickHouse pushes filters to Parquet reader
   SELECT * FROM poc.events_datalake2
   WHERE event_type = 'purchase'  -- Filter applied at read time
   ```

3. **Column Pruning**
   ```sql
   -- Only reads needed columns from Parquet
   SELECT event_type, count()
   FROM poc.events_datalake2
   GROUP BY event_type
   ```

4. **Caching**
   - Enable ClickHouse cache for frequently accessed S3 data
   - Configure in `config.xml`:
   ```xml
   <cache_enabled>true</cache_enabled>
   <cache_path>/var/lib/clickhouse/disks/s3_disk/cache/</cache_path>
   ```

## Data Lake Patterns

### Lambda Architecture

```sql
-- Hot path: MergeTree for recent data (fast writes & queries)
CREATE TABLE events_hot ENGINE = MergeTree()...

-- Cold path: S3 Parquet for historical data
CREATE TABLE events_cold ENGINE = S3(...)...

-- Union view for complete data
CREATE VIEW events_complete AS
SELECT * FROM events_hot
UNION ALL
SELECT * FROM events_cold;
```

### Data Lake + Data Warehouse Hybrid

```sql
-- Raw data lake (Parquet on S3)
CREATE TABLE raw_events ENGINE = S3(...)...

-- Curated warehouse (MergeTree on S3)
CREATE TABLE curated_events ENGINE = MergeTree()
SETTINGS storage_policy = 's3_main'
AS SELECT * FROM raw_events WHERE quality_check = true;
```

### Incremental Processing

```sql
-- Read new partitions only
INSERT INTO target_table
SELECT * FROM s3(
    'http://minio:9000/bucket/events/year=2025/month=11/day=*/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
WHERE event_date >= today() - INTERVAL 1 DAY;
```

## Verification Commands

### Check Data Lake Structure
```bash
# List parquet files in MinIO
docker exec minio-init mc ls --recursive minio/clickhouse-data/datalake2/
```

### Verify Parquet File
```sql
-- Check parquet file metadata
DESCRIBE s3(
    'http://minio:9000/clickhouse-data/datalake2/events/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
);
```

### Check File Sizes
```bash
docker exec minio sh -c "du -sh /data/clickhouse-data/datalake2/*"
```

## Example Workflows

### Workflow 1: ETL from CSV to Parquet Data Lake

```sql
-- 1. Load CSV to temporary table
CREATE TEMPORARY TABLE temp_events AS
SELECT * FROM file('events.csv', CSV);

-- 2. Write to S3 data lake in Parquet
INSERT INTO FUNCTION s3(..., 'Parquet')
SELECT * FROM temp_events;

-- 3. Query from data lake
SELECT * FROM poc.events_datalake2;
```

### Workflow 2: Query External Data Lake

```sql
-- Query Parquet files created by Spark/other tools
SELECT *
FROM s3(
    'http://minio:9000/my-datalake/spark-output/**/*.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
LIMIT 10;
```

### Workflow 3: Data Lake to Warehouse

```sql
-- Load data lake into ClickHouse warehouse
INSERT INTO poc.events_s3
SELECT * FROM poc.events_datalake2
WHERE event_date >= today() - INTERVAL 7 DAY;
```

## Comparison: Standard vs Data Lake Approach

### Before (Standard ClickHouse)
```
CSV Data → ClickHouse INSERT → MergeTree → Query
```
- ✅ Fast queries
- ⚠️ Proprietary format
- ⚠️ Single engine access

### After (Data Lake)
```
CSV Data → Parquet Converter → S3 → ClickHouse/Spark/Athena Query
```
- ✅ Open format (Parquet)
- ✅ Multiple engines can query
- ✅ Cost-effective storage
- ⚠️ Slightly slower queries

### Hybrid (Best of Both)
```
Raw Data → Parquet (S3) → ClickHouse MergeTree (S3) → Query
           ↓
           Spark/Athena (Optional)
```
- ✅ Fast ClickHouse queries
- ✅ Open format compatibility
- ✅ S3 scalability
- ✅ Flexible access patterns

## Production Considerations

1. **Partitioning Strategy**
   - Partition by date for time-series data
   - Not too many small files (min 100MB per file)
   - Not too few large files (max 1GB per file)

2. **Compression**
   - Parquet default: Snappy (good balance)
   - Consider ZSTD for better compression
   - Test your data characteristics

3. **Schema Evolution**
   - Parquet supports adding columns
   - Use nullable columns for flexibility
   - Document schema changes

4. **Access Control**
   - Set proper MinIO/S3 bucket policies
   - Use IAM roles in production
   - Encrypt sensitive data

5. **Monitoring**
   - Track S3 API costs
   - Monitor query performance
   - Set up alerts for failures

## Summary

✅ **Achieved Goals:**
- Data stored in S3 (MinIO) in Parquet format
- Data lake style architecture with partitioning
- ClickHouse as compute-only engine
- Open format compatible with other engines
- Cost-effective scalable storage

🎯 **Use Cases:**
- **Data Lake queries**: Read Parquet directly from S3
- **Hybrid architecture**: Combine with MergeTree for hot data
- **Multi-engine access**: Same data, different query engines
- **Cost optimization**: Cold data in cheap S3 storage

📊 **Result:**
- 10,000 events in Parquet format
- 331 KB storage (compressed)
- Query-able via ClickHouse S3 engine
- Compatible with Spark, Athena, Presto, etc.

---

**Next Steps:**
1. Scale to millions of rows
2. Implement incremental ETL
3. Set up automated partitioning
4. Benchmark query performance
5. Test with other query engines (Spark, Athena)

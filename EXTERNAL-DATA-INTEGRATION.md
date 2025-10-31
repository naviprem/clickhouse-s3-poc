# Reading External Data in ClickHouse

## Overview

ClickHouse can read data written to S3 by **external processes** without any special configuration. This enables true data lake architectures where multiple tools write to S3 and ClickHouse queries the data.

## Supported Scenarios

### 1. Apache Spark → S3 → ClickHouse

```python
# Spark writes Parquet to S3
df = spark.read.csv("input.csv")
df.write.parquet("s3://bucket/spark-output/")
```

```sql
-- ClickHouse reads Spark's output
SELECT * FROM s3(
    'http://minio:9000/bucket/spark-output/**/*.parquet',
    'access_key',
    'secret_key',
    'Parquet'
)
LIMIT 10;
```

### 2. Python/Pandas → S3 → ClickHouse

```python
import pandas as pd
import s3fs

# Python writes to S3
df = pd.read_csv('data.csv')
df.to_parquet('s3://bucket/python-output/data.parquet')
```

```sql
-- ClickHouse reads Python's output
CREATE TABLE external_data
ENGINE = S3(
    'http://minio:9000/bucket/python-output/data.parquet',
    'access_key',
    'secret_key',
    'Parquet'
);

SELECT * FROM external_data;
```

### 3. AWS Glue/Athena → S3 → ClickHouse

```python
# AWS Glue ETL writes partitioned Parquet
glueContext.write_dynamic_frame.from_options(
    frame = datasource,
    connection_type = "s3",
    connection_options = {"path": "s3://bucket/glue-output/"},
    format = "parquet",
    format_options = {"compression": "snappy"}
)
```

```sql
-- ClickHouse reads Glue's output
SELECT * FROM s3(
    'http://s3.amazonaws.com/bucket/glue-output/**/*.parquet',
    'AKIAIOSFODNN7EXAMPLE',
    'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY',
    'Parquet'
);
```

### 4. Kafka → S3 (via Kafka Connect) → ClickHouse

```properties
# Kafka Connect S3 Sink writes Parquet
connector.class=io.confluent.connect.s3.S3SinkConnector
s3.bucket.name=my-bucket
format.class=io.confluent.connect.s3.format.parquet.ParquetFormat
```

```sql
-- ClickHouse reads Kafka's S3 output
SELECT * FROM s3(
    'http://minio:9000/my-bucket/topics/*/partition=*/*.parquet',
    'access_key',
    'secret_key',
    'Parquet'
)
WHERE _partition_id > 100;
```

## Format Compatibility

### Parquet (Recommended)

```sql
-- Read Parquet (written by any tool)
SELECT * FROM s3(
    'http://minio:9000/bucket/path/*.parquet',
    'minioadmin', 'minioadmin123', 'Parquet'
);
```

**Supported by:**
- Apache Spark
- Apache Flink
- AWS Athena
- Google BigQuery
- Snowflake
- Pandas
- PyArrow
- Presto/Trino

### CSV

```sql
-- Read CSV (written by any tool)
SELECT * FROM s3(
    'http://minio:9000/bucket/path/*.csv',
    'minioadmin', 'minioadmin123',
    'CSV', 'id UInt64, name String, value Float64'
);
```

### JSON

```sql
-- Read JSON Lines (JSONEachRow)
SELECT * FROM s3(
    'http://minio:9000/bucket/path/*.json',
    'minioadmin', 'minioadmin123',
    'JSONEachRow'
);
```

### Avro

```sql
-- Read Avro (common in Kafka pipelines)
SELECT * FROM s3(
    'http://minio:9000/bucket/path/*.avro',
    'minioadmin', 'minioadmin123',
    'Avro'
);
```

### ORC

```sql
-- Read ORC (used in Hadoop/Hive)
SELECT * FROM s3(
    'http://minio:9000/bucket/path/*.orc',
    'minioadmin', 'minioadmin123',
    'ORC'
);
```

## Partitioning Schemes

ClickHouse automatically recognizes standard partitioning patterns:

### Hive-Style Partitioning

```bash
# Directory structure created by Spark/Hive
s3://bucket/data/
  year=2025/
    month=10/
      day=30/
        part-00000.parquet
        part-00001.parquet
```

```sql
-- ClickHouse reads with partition awareness
SELECT * FROM s3(
    'http://minio:9000/bucket/data/**/*.parquet',
    'minioadmin', 'minioadmin123', 'Parquet'
)
WHERE year = 2025 AND month = 10  -- Partition pruning
SETTINGS use_hive_partitioning = 1;
```

### Date-Based Partitioning

```bash
# Common in data pipelines
s3://bucket/events/
  2025-10-30/
    events-001.parquet
    events-002.parquet
  2025-10-31/
    events-001.parquet
```

```sql
SELECT * FROM s3(
    'http://minio:9000/bucket/events/2025-10-*/*.parquet',
    'minioadmin', 'minioadmin123', 'Parquet'
);
```

## Real-World Integration Examples

### Example 1: Spark Data Lake

```python
# Spark writes partitioned Parquet
from pyspark.sql import SparkSession

spark = SparkSession.builder.appName("DataLake").getOrCreate()

# Read from various sources
df = spark.read \
    .format("kafka") \
    .option("kafka.bootstrap.servers", "kafka:9092") \
    .option("subscribe", "events") \
    .load()

# Transform
df_transformed = df.selectExpr("CAST(value AS STRING)")

# Write to S3 in Parquet with partitioning
df_transformed.write \
    .mode("append") \
    .partitionBy("year", "month", "day") \
    .parquet("s3a://datalake/events/")
```

```sql
-- ClickHouse creates external table
CREATE TABLE spark_events
(
    event_id String,
    event_time DateTime,
    event_type String,
    user_id UInt64,
    year UInt16,
    month UInt8,
    day UInt8
)
ENGINE = S3(
    'http://minio:9000/datalake/events/**/*.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
SETTINGS use_hive_partitioning = 1;

-- Query Spark's data from ClickHouse
SELECT
    event_type,
    count() as events,
    uniq(user_id) as unique_users
FROM spark_events
WHERE year = 2025 AND month = 10
GROUP BY event_type;
```

### Example 2: Python ETL Pipeline

```python
# python_etl.py
import pandas as pd
import pyarrow.parquet as pq
import pyarrow as pa
from datetime import datetime
import boto3

# Read from source
df = pd.read_csv('source_data.csv')

# Transform
df['processed_at'] = datetime.now()
df['year'] = pd.to_datetime(df['date']).dt.year
df['month'] = pd.to_datetime(df['date']).dt.month

# Write to S3 with partitioning
for (year, month), group in df.groupby(['year', 'month']):
    path = f's3://datalake/processed/year={year}/month={month:02d}/data.parquet'
    group.drop(['year', 'month'], axis=1).to_parquet(path)

print("Data written to S3 data lake")
```

```sql
-- ClickHouse reads Python ETL output
CREATE TABLE python_processed
ENGINE = S3(
    'http://minio:9000/datalake/processed/**/*.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
SETTINGS use_hive_partitioning = 1;

-- Analyze the processed data
SELECT * FROM python_processed LIMIT 10;
```

### Example 3: AWS Glue Catalog Integration

```sql
-- ClickHouse can query AWS Glue catalog tables
-- (via S3 paths registered in Glue)

SELECT * FROM s3(
    'http://s3.amazonaws.com/my-glue-bucket/warehouse/sales_fact/*',
    'AKIAIOSFODNN7EXAMPLE',
    'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY',
    'Parquet'
)
WHERE partition_date >= '2025-10-01';
```

## Schema Handling

### Auto-Detect Schema (Parquet)

```sql
-- Parquet files include schema - no need to specify
SELECT * FROM s3(
    'http://minio:9000/bucket/data.parquet',
    'minioadmin', 'minioadmin123', 'Parquet'
);
```

### Manual Schema (CSV)

```sql
-- For CSV/TSV, specify schema
SELECT * FROM s3(
    'http://minio:9000/bucket/data.csv',
    'minioadmin', 'minioadmin123',
    'CSV',
    'id UInt64, name String, value Float64, timestamp DateTime'
);
```

### Schema Discovery

```sql
-- Use DESCRIBE to discover schema
DESCRIBE s3(
    'http://minio:9000/bucket/data.parquet',
    'minioadmin', 'minioadmin123', 'Parquet'
);
```

## Performance Considerations

### 1. Format Choice

| Format | Read Speed | Compression | Schema | Best For |
|--------|------------|-------------|---------|----------|
| Parquet | Fast | Excellent | Embedded | Analytics |
| ORC | Fast | Excellent | Embedded | Analytics |
| Avro | Medium | Good | Embedded | Streaming |
| CSV | Slow | Poor | Manual | Simple data |
| JSON | Slow | Poor | Flexible | Nested data |

### 2. Partitioning

```sql
-- Good: Uses partitioning
SELECT * FROM external_table
WHERE year = 2025 AND month = 10;  -- Only scans relevant files

-- Bad: Full scan
SELECT * FROM external_table
WHERE event_time >= '2025-10-01';  -- Scans all files
```

### 3. Predicate Pushdown

```sql
-- ClickHouse pushes filters to Parquet reader
SELECT * FROM s3(..., 'Parquet')
WHERE status = 'active'  -- Filter applied during file read
  AND amount > 1000;     -- Very efficient
```

## Practical Demo

Let me create a practical example you can run:

### Step 1: Generate External Data (Python)

```python
# external_writer.py
import pandas as pd
from minio import Minio
from io import BytesIO
import random
from datetime import datetime, timedelta

# Create sample data
data = []
for i in range(1000):
    data.append({
        'id': i,
        'product': random.choice(['A', 'B', 'C', 'D']),
        'quantity': random.randint(1, 100),
        'price': round(random.uniform(10, 1000), 2),
        'timestamp': datetime.now() - timedelta(days=random.randint(0, 30))
    })

df = pd.DataFrame(data)

# Convert to Parquet
parquet_buffer = BytesIO()
df.to_parquet(parquet_buffer, engine='pyarrow', index=False)
parquet_buffer.seek(0)

# Upload to MinIO
client = Minio(
    'localhost:9000',
    access_key='minioadmin',
    secret_key='minioadmin123',
    secure=False
)

# Create bucket if needed
if not client.bucket_exists('external-data'):
    client.make_bucket('external-data')

# Upload file
client.put_object(
    'external-data',
    'sales/external_sales.parquet',
    parquet_buffer,
    length=len(parquet_buffer.getvalue()),
    content_type='application/octet-stream'
)

print("External data written to MinIO!")
```

### Step 2: Query from ClickHouse

```sql
-- Create table pointing to external data
CREATE TABLE external_sales
(
    id UInt64,
    product String,
    quantity UInt32,
    price Float64,
    timestamp DateTime
)
ENGINE = S3(
    'http://minio:9000/external-data/sales/external_sales.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
);

-- Query the external data
SELECT
    product,
    count() as sales_count,
    sum(quantity) as total_quantity,
    round(avg(price), 2) as avg_price
FROM external_sales
GROUP BY product
ORDER BY sales_count DESC;
```

## Cross-Engine Compatibility

### Data Written By Different Tools

```
┌─────────────┐
│   Spark     │────┐
└─────────────┘    │
                   │
┌─────────────┐    │    ┌──────────────┐
│   Flink     │────┼───▶│  S3 Parquet  │
└─────────────┘    │    └──────┬───────┘
                   │           │
┌─────────────┐    │           │
│   Python    │────┘           │
└─────────────┘                │
                               │
┌─────────────────────────────┐
│  Query Engines (All can read same data)  │
├─────────────────────────────┤
│  • ClickHouse               │
│  • Apache Spark             │
│  • Presto/Trino             │
│  • AWS Athena               │
│  • Google BigQuery          │
│  • Snowflake (external)     │
│  • DuckDB                   │
└─────────────────────────────┘
```

## Best Practices

### 1. Use Standard Formats
✅ **Good**: Parquet, ORC (widely compatible)
⚠️ **Avoid**: Custom formats, compressed CSV

### 2. Consistent Partitioning
✅ **Good**: `year=2025/month=10/day=30/`
⚠️ **Avoid**: `20251030/`, `Oct-30-2025/`

### 3. File Sizes
✅ **Good**: 100MB - 1GB per file
⚠️ **Avoid**: Many tiny files (<10MB) or huge files (>5GB)

### 4. Compression
✅ **Good**: Snappy, ZSTD (balance)
⚠️ **Avoid**: Uncompressed (wastes space), GZIP (slow)

### 5. Schema Documentation
✅ **Good**: Document schema changes, use compatible types
⚠️ **Avoid**: Breaking schema changes

## Troubleshooting

### Issue: "Cannot extract table structure"

```sql
-- Problem: ClickHouse can't detect schema
SELECT * FROM s3('...', 'Parquet');

-- Solution: Specify schema manually
SELECT * FROM s3('...', 'Parquet', 'col1 String, col2 UInt64');
```

### Issue: "No files found" (404)

```bash
# Verify files exist
docker exec minio-init mc ls minio/bucket/path/

# Check permissions
docker exec minio-init mc anonymous set download minio/bucket/
```

### Issue: Slow queries

```sql
-- Enable caching
ALTER TABLE external_table MODIFY SETTING cache_enabled = 1;

-- Or use partitioning
SELECT * FROM external_table
WHERE partition_column = 'value';  -- Only scans relevant partitions
```

## Summary

✅ **Yes, ClickHouse can read external data:**
- Written by Spark, Flink, Python, Glue, etc.
- In standard formats (Parquet, ORC, Avro, CSV, JSON)
- With standard partitioning (Hive-style)
- No special configuration needed

✅ **Benefits:**
- True data lake architecture
- Multiple tools can write
- Multiple engines can read
- No vendor lock-in
- Cost-effective storage

✅ **Common Use Cases:**
- Spark ETL → S3 → ClickHouse analytics
- Kafka → S3 (via Connect) → ClickHouse queries
- Python pipelines → S3 → ClickHouse dashboards
- Cross-platform data sharing

**The key insight**: S3 + open formats (like Parquet) create a universal data layer that any tool can read/write!

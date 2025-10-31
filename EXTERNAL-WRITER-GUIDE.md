# Writing Data from External Processes - Step by Step

This guide shows how to **truly** write data from external processes (Python, Spark, etc.) to S3, then query it with ClickHouse.

## Prerequisites

Make sure ClickHouse and MinIO are running:
```bash
docker-compose ps
# All services should be healthy
```

---

## Method 1: Python with boto3 (Recommended)

### Step 1: Install Python Dependencies

```bash
pip3 install pandas pyarrow boto3
```

### Step 2: Run the External Writer

```bash
python3 external_writer.py
```

**What this does:**
1. Generates 5,000 sales records in Python
2. Converts to Parquet format
3. Uploads to MinIO using boto3 (S3 API)
4. Creates both single file and partitioned versions

**Expected output:**
```
Writing Real External Data from Python to S3
============================================================
Step 1: Generating sales data...
  ✓ Generated 5000 sales records

Step 2: Converting to Parquet format...
  ✓ Parquet file created: 145.23 KB

Step 3: Uploading to MinIO (S3) using boto3...
  ✓ File uploaded to s3://clickhouse-data/external-python/sales/sales_data.parquet
  ✓ File size in S3: 145.23 KB

Step 4: Writing partitioned data (Hive-style)...
  ✓ Uploaded partition: year=2025/month=08 (1672 records)
  ✓ Uploaded partition: year=2025/month=09 (1655 records)
  ✓ Uploaded partition: year=2025/month=10 (1673 records)

SUCCESS! External data written to S3
```

### Step 3: Verify Upload in MinIO

```bash
# List files using MinIO client
docker exec minio-init mc ls --recursive minio/clickhouse-data/external-python/
```

**Expected:**
```
[DATE] 145KiB external-python/sales/sales_data.parquet
[DATE]  50KiB external-python/sales_partitioned/year=2025/month=08/data.parquet
[DATE]  50KiB external-python/sales_partitioned/year=2025/month=09/data.parquet
[DATE]  50KiB external-python/sales_partitioned/year=2025/month=10/data.parquet
```

### Step 4: Query from ClickHouse (No Table Needed!)

```bash
# Ad-hoc query directly from the file
docker exec clickhouse clickhouse-client --password=clickhouse123 --query="
SELECT
    product,
    region,
    count() as sales,
    sum(quantity) as total_quantity,
    round(avg(price), 2) as avg_price
FROM s3(
    'http://minio:9000/clickhouse-data/external-python/sales/sales_data.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
GROUP BY product, region
ORDER BY sales DESC
LIMIT 10
FORMAT PrettyCompact
"
```

### Step 5: Create Permanent Table (Optional)

```bash
docker exec -i clickhouse clickhouse-client --password=clickhouse123 << 'EOF'
-- Create table pointing to Python's data
CREATE TABLE external_python_sales
(
    sale_id UInt64,
    product String,
    region String,
    quantity UInt32,
    price Float64,
    sale_date String,
    customer_id UInt32
)
ENGINE = S3(
    'http://minio:9000/clickhouse-data/external-python/sales/sales_data.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
);

SELECT 'Table created!' as status;
EOF
```

### Step 6: Query Using the Table

```bash
docker exec clickhouse clickhouse-client --password=clickhouse123 --query="
SELECT
    product,
    count() as sales,
    round(sum(price * quantity), 2) as revenue
FROM external_python_sales
GROUP BY product
ORDER BY revenue DESC
FORMAT PrettyCompact
"
```

---

## Method 2: Python with MinIO Client Library

Alternative approach using MinIO's Python SDK:

```python
#!/usr/bin/env python3
from minio import Minio
import pandas as pd
from io import BytesIO

# Create MinIO client
client = Minio(
    'localhost:9000',
    access_key='minioadmin',
    secret_key='minioadmin123',
    secure=False
)

# Generate data
df = pd.DataFrame({
    'id': range(1000),
    'value': [i * 2 for i in range(1000)]
})

# Convert to Parquet
buffer = BytesIO()
df.to_parquet(buffer, engine='pyarrow', index=False)
buffer.seek(0)

# Upload to MinIO
client.put_object(
    'clickhouse-data',
    'external-python/my_data.parquet',
    buffer,
    length=len(buffer.getvalue()),
    content_type='application/octet-stream'
)

print("Data uploaded successfully!")
```

---

## Method 3: Using Spark (For Big Data)

If you have Spark running:

```python
from pyspark.sql import SparkSession

spark = SparkSession.builder \
    .appName("WriteToMinIO") \
    .config("spark.hadoop.fs.s3a.endpoint", "http://localhost:9000") \
    .config("spark.hadoop.fs.s3a.access.key", "minioadmin") \
    .config("spark.hadoop.fs.s3a.secret.key", "minioadmin123") \
    .config("spark.hadoop.fs.s3a.path.style.access", "true") \
    .config("spark.hadoop.fs.s3a.impl", "org.apache.hadoop.fs.s3a.S3AFileSystem") \
    .getOrCreate()

# Create DataFrame
data = [(1, "Product A", 100.0), (2, "Product B", 200.0)]
df = spark.createDataFrame(data, ["id", "product", "price"])

# Write to S3 (MinIO) in Parquet format
df.write \
    .mode("overwrite") \
    .parquet("s3a://clickhouse-data/spark-output/products/")

print("Spark data written to MinIO!")
```

Then query from ClickHouse:
```sql
SELECT * FROM s3(
    'http://minio:9000/clickhouse-data/spark-output/products/*.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
);
```

---

## Method 4: Using AWS CLI (For Real AWS S3)

If you want to use real AWS S3 instead of MinIO:

```bash
# Configure AWS CLI
aws configure
# Enter your AWS Access Key ID
# Enter your AWS Secret Access Key
# Region: us-east-1

# Upload local parquet file to S3
aws s3 cp data.parquet s3://my-bucket/data/data.parquet
```

Then query from ClickHouse:
```sql
SELECT * FROM s3(
    'https://my-bucket.s3.amazonaws.com/data/data.parquet',
    'YOUR_AWS_ACCESS_KEY',
    'YOUR_AWS_SECRET_KEY',
    'Parquet'
);
```

---

## Method 5: Using curl (Simple Upload)

For quick testing:

```bash
# Create a simple CSV file
cat > test_data.csv << EOF
id,name,value
1,Alice,100
2,Bob,200
3,Charlie,300
EOF

# Upload to MinIO using curl
curl -X PUT \
  -H "Host: clickhouse-data.localhost:9000" \
  --data-binary @test_data.csv \
  "http://minioadmin:minioadmin123@localhost:9000/clickhouse-data/external-csv/test.csv"
```

---

## Verification Steps

### 1. Check File Exists in MinIO

```bash
# Using mc client
docker exec minio-init mc ls minio/clickhouse-data/external-python/sales/

# Using MinIO Console (Browser)
# Open: http://localhost:9001
# Login: minioadmin / minioadmin123
# Navigate to: clickhouse-data/external-python/
```

### 2. Inspect Parquet Schema

```bash
docker exec clickhouse clickhouse-client --password=clickhouse123 --query="
DESCRIBE s3(
    'http://minio:9000/clickhouse-data/external-python/sales/sales_data.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
FORMAT PrettyCompact
"
```

### 3. Check File Size

```bash
docker exec minio-init mc stat minio/clickhouse-data/external-python/sales/sales_data.parquet
```

### 4. Count Records

```bash
docker exec clickhouse clickhouse-client --password=clickhouse123 --query="
SELECT count() as total_records
FROM s3(
    'http://minio:9000/clickhouse-data/external-python/sales/sales_data.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
"
```

---

## Troubleshooting

### Error: "Connection refused" when running Python script

**Problem:** Can't connect to MinIO on localhost:9000

**Solutions:**
```bash
# Check MinIO is running
docker ps | grep minio

# Check MinIO port
docker port minio

# Test MinIO endpoint
curl http://localhost:9000/minio/health/live
```

### Error: "NoSuchBucket"

**Problem:** Bucket doesn't exist

**Solution:**
```bash
# Create bucket
docker exec minio-init mc mb minio/clickhouse-data --ignore-existing

# Set permissions
docker exec minio-init mc anonymous set public minio/clickhouse-data
```

### Error: "Access Denied" from ClickHouse

**Problem:** ClickHouse can't read from S3

**Solution:**
```bash
# Verify bucket permissions
docker exec minio-init mc anonymous get minio/clickhouse-data

# Set public read access
docker exec minio-init mc anonymous set download minio/clickhouse-data
```

### Error: File uploaded but ClickHouse gets 404

**Problem:** File not accessible via S3 API

**Solution:**
- Make sure you're using boto3 or mc client (not `docker cp`)
- Files copied with `docker cp` go to filesystem, not S3 API
- Use `s3_client.put_object()` (boto3) or `mc cp` (MinIO client)

---

## Comparison: Real vs Simulated

### ❌ Simulated (Not Real External)
```sql
-- This writes from ClickHouse (not external)
INSERT INTO FUNCTION s3(...)
SELECT * FROM clickhouse_table;
```

### ✅ Real External
```python
# This writes from Python (truly external)
import boto3
s3_client = boto3.client('s3', ...)
s3_client.put_object(Bucket='...', Key='...', Body=data)
```

---

## Summary

**Real external data writing methods:**

1. ✅ **Python + boto3** (Recommended) - `external_writer.py`
2. ✅ **Python + MinIO SDK** - Direct MinIO library
3. ✅ **Apache Spark** - For big data processing
4. ✅ **AWS CLI** - For AWS S3
5. ✅ **Any S3-compatible tool** - Rclone, s3cmd, etc.

**Key insight:** Once data is in S3 (MinIO) as Parquet, ClickHouse can query it immediately, no matter which tool wrote it!

---

## Next Steps

1. **Run the external writer:**
   ```bash
   python3 external_writer.py
   ```

2. **Query the data:**
   ```bash
   docker exec clickhouse clickhouse-client --password=clickhouse123 \
     --query="SELECT * FROM s3('http://minio:9000/clickhouse-data/external-python/sales/sales_data.parquet', 'minioadmin', 'minioadmin123', 'Parquet') LIMIT 10"
   ```

3. **Explore partitioned data:**
   ```bash
   docker exec clickhouse clickhouse-client --password=clickhouse123 \
     --query="SELECT * FROM s3('http://minio:9000/clickhouse-data/external-python/sales_partitioned/**/*.parquet', 'minioadmin', 'minioadmin123', 'Parquet') LIMIT 10"
   ```

🎉 **You're now reading truly external data in ClickHouse!**

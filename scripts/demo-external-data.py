#!/usr/bin/env python3
"""
Demo: Write data from Python to S3, then query with ClickHouse
This simulates data written by external processes (Spark, Flink, etc.)
"""

import pandas as pd
import pyarrow.parquet as pq
import random
from datetime import datetime, timedelta
import subprocess
import time

print("=" * 70)
print("Demo: External Data Integration")
print("=" * 70)
print()

# Step 1: Generate sample data (simulating external process)
print("Step 1: Generating sample data (simulating Spark/Flink output)...")
data = []
products = ['Laptop', 'Phone', 'Tablet', 'Monitor', 'Keyboard', 'Mouse']
regions = ['US', 'EU', 'APAC', 'LATAM']

for i in range(5000):
    sale_date = datetime.now() - timedelta(days=random.randint(0, 90))
    data.append({
        'sale_id': i + 1,
        'product': random.choice(products),
        'region': random.choice(regions),
        'quantity': random.randint(1, 50),
        'price': round(random.uniform(50, 2000), 2),
        'sale_date': sale_date,
        'year': sale_date.year,
        'month': sale_date.month
    })

df = pd.DataFrame(data)
print(f"  ✓ Generated {len(df)} sales records")
print()

# Step 2: Write to local parquet files (simulating external writer)
print("Step 2: Writing Parquet files (simulating external ETL)...")
output_dir = 'sample-data/external/'
import os
os.makedirs(output_dir, exist_ok=True)

# Write overall file
overall_file = f'{output_dir}sales_all.parquet'
df.drop(['year', 'month'], axis=1).to_parquet(overall_file, engine='pyarrow', index=False)
print(f"  ✓ Wrote {overall_file}")

# Write partitioned files (Hive-style)
for (year, month), group in df.groupby(['year', 'month']):
    partition_dir = f'{output_dir}sales_partitioned/year={year}/month={month:02d}/'
    os.makedirs(partition_dir, exist_ok=True)
    partition_file = f'{partition_dir}sales.parquet'
    group.drop(['year', 'month'], axis=1).to_parquet(partition_file, engine='pyarrow', index=False)
    print(f"  ✓ Wrote partition: year={year}/month={month:02d} ({len(group)} records)")

print()

# Step 3: Upload to MinIO
print("Step 3: Uploading to MinIO (S3-compatible storage)...")
try:
    # Copy files to MinIO container
    subprocess.run([
        'docker', 'cp',
        'sample-data/external/',
        'minio:/data/clickhouse-data/external/'
    ], check=True, capture_output=True)
    print("  ✓ Files uploaded to MinIO")
except subprocess.CalledProcessError as e:
    print(f"  ⚠ Upload failed (this is OK if MinIO not running): {e}")
print()

# Step 4: Create ClickHouse tables
print("Step 4: Creating ClickHouse tables to read external data...")

sql_commands = """
-- Table 1: Read all sales from single file
CREATE OR REPLACE TABLE external_sales_all
(
    sale_id UInt64,
    product String,
    region String,
    quantity UInt32,
    price Float64,
    sale_date DateTime
)
ENGINE = S3(
    'http://minio:9000/clickhouse-data/external/sales_all.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
);

-- Table 2: Read partitioned sales (Hive-style)
CREATE OR REPLACE TABLE external_sales_partitioned
(
    sale_id UInt64,
    product String,
    region String,
    quantity UInt32,
    price Float64,
    sale_date DateTime
)
ENGINE = S3(
    'http://minio:9000/clickhouse-data/external/sales_partitioned/**/*.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
SETTINGS use_hive_partitioning = 1;

SELECT 'Tables created successfully!' as status;
"""

try:
    result = subprocess.run([
        'docker', 'exec', '-i', 'clickhouse',
        'clickhouse-client', '--password=clickhouse123'
    ], input=sql_commands, capture_output=True, text=True, check=True)
    print("  ✓ ClickHouse tables created")
    print(f"     {result.stdout.strip()}")
except subprocess.CalledProcessError as e:
    print(f"  ⚠ Failed to create tables: {e.stderr}")
print()

# Step 5: Query the data
print("Step 5: Querying external data from ClickHouse...")
print()

queries = [
    ("Total sales count",
     "SELECT count() as total_sales FROM external_sales_all"),

    ("Sales by product",
     "SELECT product, count() as sales, sum(quantity) as total_qty, round(avg(price), 2) as avg_price FROM external_sales_all GROUP BY product ORDER BY sales DESC"),

    ("Sales by region",
     "SELECT region, count() as sales, round(sum(price * quantity), 2) as revenue FROM external_sales_all GROUP BY region ORDER BY revenue DESC"),

    ("Recent sales (last 30 days)",
     "SELECT count() as recent_sales FROM external_sales_all WHERE sale_date >= now() - INTERVAL 30 DAY"),
]

for title, query in queries:
    print(f"Query: {title}")
    print("-" * 70)
    try:
        result = subprocess.run([
            'docker', 'exec', 'clickhouse',
            'clickhouse-client', '--password=clickhouse123',
            '--query', query,
            '--format', 'PrettyCompact'
        ], capture_output=True, text=True, check=True)
        print(result.stdout)
    except subprocess.CalledProcessError as e:
        print(f"Error: {e.stderr}")
    print()

# Summary
print("=" * 70)
print("Summary")
print("=" * 70)
print()
print("✅ What happened:")
print("  1. Python generated 5,000 sales records")
print("  2. Data written to Parquet files (simulating Spark/Flink)")
print("  3. Files uploaded to MinIO (S3-compatible storage)")
print("  4. ClickHouse created external tables pointing to files")
print("  5. ClickHouse queried the data without copying it")
print()
print("🎯 Key insight:")
print("  - Data written by ANY tool (Python, Spark, Flink, etc.)")
print("  - Stored in S3 in open format (Parquet)")
print("  - Queried by ClickHouse without data duplication")
print("  - Same files can also be queried by Spark, Athena, Presto, etc.")
print()
print("📊 Results:")
print(f"  - Files: sample-data/external/")
print(f"  - MinIO: clickhouse-data/external/")
print(f"  - Tables: external_sales_all, external_sales_partitioned")
print()
print("Next: Try querying with:")
print("  docker exec clickhouse clickhouse-client --password=clickhouse123 \\")
print("    --query='SELECT * FROM external_sales_all LIMIT 10'")
print()

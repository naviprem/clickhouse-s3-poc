#!/usr/bin/env python3
"""
External Data Writer with DAILY Hive-style Partitioning
Writes data in format: year=YYYY/month=MM/day=DD/data.parquet
"""

import pandas as pd
import pyarrow.parquet as pq
import pyarrow as pa
from datetime import datetime, timedelta
import random
import boto3
from io import BytesIO

print("=" * 70)
print("Writing External Data with DAILY Hive-Style Partitioning")
print("=" * 70)
print()

# Step 1: Generate data
print("Step 1: Generating sales data...")
data = []
products = ['Laptop', 'Phone', 'Tablet', 'Monitor', 'Keyboard', 'Mouse', 'Headset']
regions = ['US-East', 'US-West', 'EU-North', 'EU-South', 'APAC', 'LATAM']

for i in range(10000):
    sale_date = datetime.now() - timedelta(days=random.randint(0, 90))
    data.append({
        'sale_id': i + 1,
        'product': random.choice(products),
        'region': random.choice(regions),
        'quantity': random.randint(1, 50),
        'price': round(random.uniform(50, 2000), 2),
        'sale_date': sale_date.isoformat(),
        'customer_id': random.randint(1000, 9999)
    })

df = pd.DataFrame(data)
print(f"  ✓ Generated {len(df)} sales records")
print()

# Step 2: Add partition columns
print("Step 2: Creating partition columns (year, month, day)...")
df['sale_datetime'] = pd.to_datetime(df['sale_date'])
df['year'] = df['sale_datetime'].dt.year
df['month'] = df['sale_datetime'].dt.month
df['day'] = df['sale_datetime'].dt.day
print(f"  ✓ Partition columns added")
print()

# Step 3: Upload to MinIO with DAILY partitioning
print("Step 3: Writing partitioned data to MinIO (S3)...")
print("  Format: year=YYYY/month=MM/day=DD/data.parquet")
print()

try:
    # Configure boto3 for MinIO
    s3_client = boto3.client(
        's3',
        endpoint_url='http://localhost:9000',
        aws_access_key_id='minioadmin',
        aws_secret_access_key='minioadmin123',
        region_name='us-east-1'
    )

    bucket_name = 'clickhouse-data'
    partition_count = 0

    # Group by year, month, day and write separate files
    for (year, month, day), group in df.groupby(['year', 'month', 'day']):
        # Remove partition columns from data (they're in the path)
        partition_data = group.drop(['year', 'month', 'day', 'sale_datetime'], axis=1)

        # Convert to Parquet
        parquet_buffer = BytesIO()
        partition_data.to_parquet(
            parquet_buffer,
            engine='pyarrow',
            index=False,
            compression='snappy'
        )
        parquet_buffer.seek(0)

        # Create Hive-style path
        partition_key = f'external-python/sales_daily_partitioned/year={year}/month={month:02d}/day={day:02d}/data.parquet'

        # Upload to S3
        s3_client.put_object(
            Bucket=bucket_name,
            Key=partition_key,
            Body=parquet_buffer.getvalue(),
            ContentType='application/octet-stream'
        )

        partition_count += 1
        print(f"  ✓ Partition: year={year}/month={month:02d}/day={day:02d} ({len(group):4d} records, {len(parquet_buffer.getvalue())/1024:6.2f} KB)")

    print()
    print(f"  ✓ Total partitions written: {partition_count}")
    print()

except Exception as e:
    print(f"  ⚠ Upload failed: {e}")
    print()
    print("  Make sure:")
    print("  - Docker is running")
    print("  - MinIO is accessible on localhost:9000")
    exit(1)

# Summary
print("=" * 70)
print("SUCCESS! Data written with Hive-style daily partitioning")
print("=" * 70)
print()
print("📁 Partition structure in MinIO:")
print("   external-python/sales_daily_partitioned/")
print("   ├── year=2025/")
print("   │   ├── month=08/")
print("   │   │   ├── day=01/data.parquet")
print("   │   │   ├── day=02/data.parquet")
print("   │   │   └── ...")
print("   │   ├── month=09/")
print("   │   │   ├── day=01/data.parquet")
print("   │   │   └── ...")
print("   │   └── month=10/")
print("   │       ├── day=01/data.parquet")
print("   │       └── ...")
print()
print("🔍 Data summary:")
print(f"  - Total records: {len(df)}")
print(f"  - Date range: {df['sale_datetime'].min()} to {df['sale_datetime'].max()}")
print(f"  - Partitions: {partition_count} (one per day)")
print()
print("📊 Sample partition paths:")
sample_partitions = df.groupby(['year', 'month', 'day']).size().head(3)
for (year, month, day), count in sample_partitions.items():
    print(f"  - year={year}/month={month:02d}/day={day:02d}/ ({count} records)")
print()
print("✅ Now query from ClickHouse with partition pruning!")

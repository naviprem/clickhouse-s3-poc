#!/usr/bin/env python3
"""
Real External Data Writer - Write Parquet to S3/MinIO from Python
This demonstrates true external data that ClickHouse can read
"""

import pandas as pd
import pyarrow.parquet as pq
import pyarrow as pa
from datetime import datetime, timedelta
import random
import boto3
from io import BytesIO

print("=" * 70)
print("Writing Real External Data from Python to S3")
print("=" * 70)
print()

# Step 1: Generate data (simulating real business data)
print("Step 1: Generating sales data...")
data = []
products = ['Laptop', 'Phone', 'Tablet', 'Monitor', 'Keyboard', 'Mouse', 'Headset']
regions = ['US-East', 'US-West', 'EU-North', 'EU-South', 'APAC', 'LATAM']

for i in range(5000):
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
print(f"  ✓ Columns: {list(df.columns)}")
print()

# Step 2: Write to Parquet (in memory first)
print("Step 2: Converting to Parquet format...")
parquet_buffer = BytesIO()
df.to_parquet(parquet_buffer, engine='pyarrow', index=False, compression='snappy')
parquet_buffer.seek(0)
parquet_size = len(parquet_buffer.getvalue())
print(f"  ✓ Parquet file created: {parquet_size / 1024:.2f} KB")
print()

# Step 3: Upload to MinIO using boto3 (S3-compatible)
print("Step 3: Uploading to MinIO (S3) using boto3...")
try:
    # Configure boto3 for MinIO
    s3_client = boto3.client(
        's3',
        endpoint_url='http://localhost:9000',
        aws_access_key_id='minioadmin',
        aws_secret_access_key='minioadmin123',
        region_name='us-east-1'
    )

    # Upload the parquet file
    bucket_name = 'clickhouse-data'
    object_key = 'external-python/sales/sales_data.parquet'

    s3_client.put_object(
        Bucket=bucket_name,
        Key=object_key,
        Body=parquet_buffer.getvalue(),
        ContentType='application/octet-stream'
    )

    print(f"  ✓ File uploaded to s3://{bucket_name}/{object_key}")
    print()

    # Verify upload
    response = s3_client.head_object(Bucket=bucket_name, Key=object_key)
    print(f"  ✓ File size in S3: {response['ContentLength'] / 1024:.2f} KB")
    print()

except Exception as e:
    print(f"  ⚠ Upload failed: {e}")
    print()
    print("  Make sure:")
    print("  - Docker is running")
    print("  - MinIO is accessible on localhost:9000")
    print("  - Bucket 'clickhouse-data' exists")
    exit(1)

# Step 4: Write partitioned data (Hive-style)
print("Step 4: Writing partitioned data (Hive-style)...")
df['year'] = pd.to_datetime(df['sale_date']).dt.year
df['month'] = pd.to_datetime(df['sale_date']).dt.month

for (year, month), group in df.groupby(['year', 'month']):
    # Create parquet for this partition
    partition_buffer = BytesIO()
    group.drop(['year', 'month'], axis=1).to_parquet(
        partition_buffer,
        engine='pyarrow',
        index=False,
        compression='snappy'
    )
    partition_buffer.seek(0)

    # Upload to S3 with partition path
    partition_key = f'external-python/sales_partitioned/year={year}/month={month:02d}/data.parquet'

    try:
        s3_client.put_object(
            Bucket=bucket_name,
            Key=partition_key,
            Body=partition_buffer.getvalue(),
            ContentType='application/octet-stream'
        )
        print(f"  ✓ Uploaded partition: year={year}/month={month:02d} ({len(group)} records)")
    except Exception as e:
        print(f"  ⚠ Failed to upload partition: {e}")

print()

# Summary
print("=" * 70)
print("SUCCESS! External data written to S3")
print("=" * 70)
print()
print("📁 Files created in MinIO:")
print("  1. external-python/sales/sales_data.parquet")
print("  2. external-python/sales_partitioned/year=YYYY/month=MM/data.parquet")
print()
print("🔍 Data summary:")
print(f"  - Total records: {len(df)}")
print(f"  - Date range: {df['sale_date'].min()} to {df['sale_date'].max()}")
print(f"  - Products: {df['product'].nunique()}")
print(f"  - Regions: {df['region'].nunique()}")
print()
print("📊 Sample data:")
print(df.head(3).to_string())
print()
print("✅ Now you can query this data from ClickHouse!")
print()
print("Next step: Run the ClickHouse queries to read this external data")

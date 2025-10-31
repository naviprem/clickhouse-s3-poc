# ClickHouse S3 Compute-Only PoC

This project demonstrates using open-source ClickHouse as a compute-only engine with all data stored in S3-compatible storage (MinIO). This architecture separates compute from storage, allowing for flexible scaling and cost optimization.

## 🎯 **NEW: Data Lake Architecture with Parquet**
This PoC now includes a **data lake implementation** with:
- ✅ **Parquet format** for efficient columnar storage
- ✅ **Hive-style partitioning** (year=YYYY/month=MM/day=DD)
- ✅ **Direct S3 querying** without data duplication
- ✅ **Multi-engine compatibility** (ClickHouse, Spark, Athena, etc.)

**👉 See [DATALAKE.md](DATALAKE.md) for complete data lake documentation**

## Architecture Overview

```
┌─────────────────┐         ┌──────────────────┐
│   ClickHouse    │────────▶│      MinIO       │
│  (Compute Only) │  Reads  │  (S3 Storage)    │
│                 │◀────────│                  │
└─────────────────┘ Writes  └──────────────────┘
 Port: 8123 (HTTP)            Port: 9000 (API)
 Port: 9002 (Native)          Port: 9001 (Console)
```

### Components

- **ClickHouse**: Open-source analytical database serving as the compute layer
- **MinIO**: S3-compatible object storage for data persistence
- **Docker Compose**: Container orchestration for easy setup

### Key Features

- All table data stored in S3 (MinIO)
- Minimal local storage (only metadata and cache)
- Demonstrates true compute-storage separation
- Multiple storage policies (pure S3, cached S3)
- Support for S3 table functions for direct querying

## Prerequisites

- Docker and Docker Compose installed
- Python 3.7+ (for data generation)
- At least 4GB RAM available
- 10GB disk space

## Quick Start

### 1. Start the Services

```bash
# Start MinIO and ClickHouse
docker-compose up -d

# Check services are running
docker-compose ps
```

**Services will be available at:**
- ClickHouse HTTP: http://localhost:8123
- ClickHouse Native: localhost:9002
- MinIO Console: http://localhost:9001 (login: minioadmin/minioadmin123)
- MinIO API: http://localhost:9000

### 2. Generate Sample Data

```bash
# Generate sample CSV files
python3 sample-data/generate_data.py
```

This creates:
- `sample-data/events.csv` - 100,000 event records
- `sample-data/user_activities.csv` - 50,000 activity records

### 3. Load Data into ClickHouse

```bash
# Load events data
docker exec -i clickhouse clickhouse-client \
  --password=clickhouse123 \
  --query="$(cat queries/01-load-data.sql)" \
  < sample-data/events.csv

# Load user activities data
docker exec -i clickhouse clickhouse-client \
  --password=clickhouse123 \
  --query="INSERT INTO poc.user_activities_s3 FORMAT CSV" \
  < sample-data/user_activities.csv
```

### 4. Verify Data is in S3

```bash
# Check storage location
docker exec -i clickhouse clickhouse-client \
  --password=clickhouse123 \
  --query="$(cat queries/02-verify-storage.sql)"
```

You can also verify in MinIO Console:
1. Open http://localhost:9001
2. Login with minioadmin/minioadmin123
3. Browse the `clickhouse-data` bucket

### 5. Run Example Queries

```bash
# Run example analytical queries
docker exec -i clickhouse clickhouse-client \
  --password=clickhouse123 \
  < queries/03-example-queries.sql
```

## Project Structure

```
clickhouse-s3-poc/
├── docker-compose.yml              # Container orchestration
├── clickhouse-config/
│   ├── config.xml                  # S3 storage configuration
│   └── users.xml                   # User authentication
├── init-scripts/
│   └── 01-create-tables.sql        # Table creation scripts
├── sample-data/
│   ├── generate_data.py            # Data generation script
│   ├── events.csv                  # Generated events (after running script)
│   └── user_activities.csv         # Generated activities (after running script)
├── queries/
│   ├── 01-load-data.sql            # Data loading queries
│   ├── 02-verify-storage.sql       # Storage verification queries
│   ├── 03-example-queries.sql      # Analytical query examples
│   └── 04-s3-table-function.sql    # S3 table function examples
└── README.md                       # This file
```

## Storage Policies

The PoC demonstrates two storage policies:

### 1. s3_main (Pure S3)
All data is stored directly in S3:
```sql
SETTINGS storage_policy = 's3_main'
```

### 2. s3_cached (Hybrid)
Small/hot data on local disk, large/cold data in S3:
```sql
SETTINGS storage_policy = 's3_cached'
```

## Key SQL Examples

### Create S3-Backed Table
```sql
CREATE TABLE poc.events_s3
(
    event_id UUID,
    event_time DateTime,
    event_type String,
    user_id UInt64,
    properties String
)
ENGINE = MergeTree()
ORDER BY (event_time, event_id)
SETTINGS storage_policy = 's3_main';
```

### Query Directly from S3
```sql
SELECT * FROM s3(
    'http://minio:9000/clickhouse-data/file.csv',
    'minioadmin',
    'minioadmin123',
    'CSV'
) LIMIT 10;
```

### Check Storage Usage
```sql
SELECT
    table,
    disk_name,
    formatReadableSize(sum(bytes_on_disk)) AS size
FROM system.parts
WHERE database = 'poc' AND active = 1
GROUP BY table, disk_name;
```

## Verification Checklist

To verify the compute-only model:

- [ ] Tables use `storage_policy = 's3_main'`
- [ ] Data visible in MinIO console under `clickhouse-data` bucket
- [ ] Query `system.parts` shows `disk_name = 's3_disk'`
- [ ] Local disk usage minimal (only metadata)
- [ ] Queries successfully read from S3
- [ ] Can insert new data and it appears in S3

## Performance Considerations

### Advantages
- Scalable storage independent of compute
- Cost-effective for large datasets
- Easy backup and disaster recovery
- Multiple ClickHouse instances can share data

### Tradeoffs
- Higher query latency vs local storage (network overhead)
- S3 API costs for frequent access
- Cache configuration critical for performance

### Optimization Tips
1. **Enable caching**: Configured in `config.xml`
2. **Partition strategically**: Reduces data scanned
3. **Use compression**: Reduces S3 bandwidth
4. **Tune cache size**: Balance memory vs S3 reads
5. **Monitor S3 metrics**: Track GET/PUT operations

## Monitoring

### Check ClickHouse Status
```bash
docker exec clickhouse clickhouse-client \
  --password=clickhouse123 \
  --query="SELECT 1"
```

### View Logs
```bash
# ClickHouse logs
docker logs clickhouse

# MinIO logs
docker logs minio
```

### Resource Usage
```bash
docker stats
```

## Troubleshooting

### ClickHouse can't connect to MinIO
- Verify MinIO is healthy: `docker-compose ps`
- Check network: `docker network inspect clickhouse-s3-poc_clickhouse-network`
- Verify credentials in `clickhouse-config/config.xml`

### Data not appearing in S3
- Check storage policy: Run `queries/02-verify-storage.sql`
- Verify MinIO bucket exists: Check MinIO console
- Check ClickHouse logs: `docker logs clickhouse`

### Slow query performance
- Increase cache size in `config.xml`
- Add proper indexes and partitioning
- Monitor with: `SELECT * FROM system.query_log ORDER BY event_time DESC LIMIT 10`

### Permission errors
- Ensure MinIO credentials are correct
- Check bucket policies in MinIO console
- Verify ClickHouse user has proper permissions

## Cleanup

```bash
# Stop and remove containers
docker-compose down

# Remove all data (including S3 storage)
docker-compose down -v

# Remove generated CSV files
rm sample-data/*.csv
```

## Advanced Topics

### Using Parquet Format
```sql
-- Create table for Parquet
CREATE TABLE poc.events_parquet
ENGINE = MergeTree()
ORDER BY event_time
SETTINGS storage_policy = 's3_main';

-- Export to Parquet in S3
INSERT INTO FUNCTION s3(
    'http://minio:9000/clickhouse-data/events.parquet',
    'minioadmin',
    'minioadmin123',
    'Parquet'
)
SELECT * FROM poc.events_s3;
```

### Multi-Region Setup
- Configure multiple S3 endpoints
- Use ClickHouse replication
- Implement cross-region disaster recovery

### Production Considerations
- Use separate ClickHouse and MinIO clusters
- Implement proper authentication and encryption
- Monitor S3 costs and optimize access patterns
- Set up automated backups
- Configure proper resource limits

## Resources

- [ClickHouse S3 Documentation](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree/#table_engine-mergetree-s3)
- [ClickHouse Storage Configuration](https://clickhouse.com/docs/en/operations/storing-data/)
- [MinIO Documentation](https://min.io/docs/minio/linux/index.html)
- [S3 Table Functions](https://clickhouse.com/docs/en/sql-reference/table-functions/s3/)

## License

This is a proof-of-concept project for demonstration purposes.

## Contributing

This is a PoC project. Feel free to fork and extend for your needs.

---

**PoC Goals Achieved:**
- ✅ ClickHouse used as compute-only engine
- ✅ All data stored in S3-compatible storage
- ✅ Open-source ClickHouse (not ClickHouse Cloud)
- ✅ MinIO for S3-compatible storage

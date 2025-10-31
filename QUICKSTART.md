# Quick Start Guide

## Start the PoC (5 minutes)

### 1. Start Services
```bash
docker-compose up -d
```

Wait for services to be healthy (~30 seconds).

### 2. Create Tables
```bash
docker exec -i clickhouse clickhouse-client --password=clickhouse123 < init-scripts/01-create-tables.sql
```

### 3. Generate Sample Data
```bash
python3 sample-data/generate_data.py
```

### 4. Load Data
```bash
# Load events (100,000 records)
docker exec -i clickhouse clickhouse-client --password=clickhouse123 \
  --query="INSERT INTO poc.events_s3 FORMAT CSV" < sample-data/events.csv
```

### 5. Verify Data is in S3
```bash
docker exec clickhouse clickhouse-client --password=clickhouse123 \
  --query="SELECT database, table, disk_name, formatReadableSize(sum(bytes_on_disk)) AS size, sum(rows) AS rows
           FROM system.parts WHERE database = 'poc' AND active = 1
           GROUP BY database, table, disk_name"
```

Expected output:
```
poc  events_s3  s3_disk  2.94 MiB  100000
```

### 6. Run a Query
```bash
docker exec clickhouse clickhouse-client --password=clickhouse123 \
  --query="SELECT event_type, count() AS count FROM poc.events_s3
           GROUP BY event_type ORDER BY count DESC"
```

### 7. View Data in MinIO
Open http://localhost:9001 in your browser:
- Username: `minioadmin`
- Password: `minioadmin123`
- Navigate to `clickhouse-data` bucket to see your data files

## Access Points

- **ClickHouse HTTP**: http://localhost:8123
- **ClickHouse Native**: localhost:9002
- **MinIO Console**: http://localhost:9001
- **ClickHouse Password**: clickhouse123

## Cleanup

```bash
# Stop services
docker-compose down

# Remove all data
docker-compose down -v
rm sample-data/*.csv
```

## Troubleshooting

**ClickHouse not starting?**
```bash
docker logs clickhouse --tail 50
```

**Can't connect?**
```bash
docker ps  # Check if containers are running
docker-compose restart clickhouse
```

**Need to reset?**
```bash
docker-compose down -v
docker-compose up -d
```

## Next Steps

See `README.md` for:
- Detailed architecture
- Example queries
- Performance tuning
- Production considerations

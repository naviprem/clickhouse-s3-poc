#!/bin/bash
set -e

echo "=========================================="
echo "ClickHouse S3 PoC - Complete Setup Script"
echo "=========================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Step 1: Start services
echo -e "${BLUE}Step 1: Starting Docker services...${NC}"
docker-compose up -d
echo -e "${GREEN}✓ Services started${NC}"
echo ""

# Step 2: Wait for services to be healthy
echo -e "${BLUE}Step 2: Waiting for services to be healthy...${NC}"
echo "Waiting for MinIO..."
until docker exec minio mc config host ls minio &>/dev/null; do
    echo -n "."
    sleep 2
done
echo -e "${GREEN}✓ MinIO is ready${NC}"

echo "Waiting for ClickHouse..."
until docker exec clickhouse clickhouse-client --password=clickhouse123 --query="SELECT 1" &>/dev/null; do
    echo -n "."
    sleep 2
done
echo -e "${GREEN}✓ ClickHouse is ready${NC}"
echo ""

# Step 3: Generate sample data
echo -e "${BLUE}Step 3: Generating sample data...${NC}"
if [ ! -f sample-data/events.csv ]; then
    python3 sample-data/generate_data.py
    echo -e "${GREEN}✓ Sample data generated${NC}"
else
    echo -e "${YELLOW}⚠ Sample data already exists, skipping generation${NC}"
fi
echo ""

# Step 4: Load data into ClickHouse
echo -e "${BLUE}Step 4: Loading data into ClickHouse...${NC}"

echo "Loading events data..."
docker exec -i clickhouse clickhouse-client \
    --password=clickhouse123 \
    --query="INSERT INTO poc.events_s3 (event_id, event_time, event_type, user_id, properties)
             FORMAT CSV" \
    < sample-data/events.csv
echo -e "${GREEN}✓ Events data loaded${NC}"

echo "Loading user activities data..."
docker exec -i clickhouse clickhouse-client \
    --password=clickhouse123 \
    --query="INSERT INTO poc.user_activities_s3 FORMAT CSV" \
    < sample-data/user_activities.csv
echo -e "${GREEN}✓ User activities data loaded${NC}"
echo ""

# Step 5: Verify storage
echo -e "${BLUE}Step 5: Verifying S3 storage...${NC}"
docker exec clickhouse clickhouse-client \
    --password=clickhouse123 \
    --query="SELECT database, table, disk_name, formatReadableSize(sum(bytes_on_disk)) AS size
             FROM system.parts
             WHERE database = 'poc' AND active = 1
             GROUP BY database, table, disk_name"
echo -e "${GREEN}✓ Storage verification complete${NC}"
echo ""

# Step 6: Run sample query
echo -e "${BLUE}Step 6: Running sample query...${NC}"
docker exec clickhouse clickhouse-client \
    --password=clickhouse123 \
    --query="SELECT event_type, count() AS count
             FROM poc.events_s3
             GROUP BY event_type
             ORDER BY count DESC"
echo -e "${GREEN}✓ Sample query executed${NC}"
echo ""

echo "=========================================="
echo -e "${GREEN}Setup Complete!${NC}"
echo "=========================================="
echo ""
echo "Services available at:"
echo "  - ClickHouse HTTP: http://localhost:8123"
echo "  - MinIO Console: http://localhost:9001"
echo "    (login: minioadmin/minioadmin123)"
echo ""
echo "Next steps:"
echo "  - Run example queries: docker exec -i clickhouse clickhouse-client --password=clickhouse123 < queries/03-example-queries.sql"
echo "  - Access MinIO console to see data in S3"
echo "  - Explore the queries/ directory for more examples"
echo ""

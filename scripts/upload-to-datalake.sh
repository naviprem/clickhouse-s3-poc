#!/bin/bash
set -e

echo "=========================================="
echo "Upload Parquet Data to MinIO Data Lake"
echo "=========================================="
echo ""

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Check if datalake directory exists
if [ ! -d "sample-data/datalake" ]; then
    echo -e "${YELLOW}Datalake directory not found. Generating parquet data first...${NC}"
    python3 sample-data/generate_parquet_data.py
    echo ""
fi

echo -e "${BLUE}Step 1: Copying parquet files to MinIO container...${NC}"
# Copy the entire datalake directory to MinIO container
docker cp sample-data/datalake/. minio:/data/clickhouse-data/datalake/
echo -e "${GREEN}✓ Files copied to MinIO container${NC}"
echo ""

echo -e "${BLUE}Step 2: Verifying files in MinIO...${NC}"
# List files in MinIO
docker exec minio sh -c "find /data/clickhouse-data/datalake -name '*.parquet' | head -20"
echo ""

echo -e "${BLUE}Step 3: Counting parquet files...${NC}"
FILE_COUNT=$(docker exec minio sh -c "find /data/clickhouse-data/datalake -name '*.parquet' | wc -l")
echo -e "${GREEN}✓ Found ${FILE_COUNT} parquet files${NC}"
echo ""

echo -e "${BLUE}Step 4: Checking directory structure...${NC}"
docker exec minio sh -c "ls -lh /data/clickhouse-data/datalake/"
echo ""

echo "=========================================="
echo -e "${GREEN}Upload Complete!${NC}"
echo "=========================================="
echo ""
echo "Data lake structure in MinIO:"
echo "  /data/clickhouse-data/datalake/events/year=YYYY/month=MM/day=DD/*.parquet"
echo "  /data/clickhouse-data/datalake/user_activities/year=YYYY/month=MM/*.parquet"
echo "  /data/clickhouse-data/datalake/user_stats/*.parquet"
echo ""
echo "Next steps:"
echo "  1. Create data lake tables:"
echo "     docker exec -i clickhouse clickhouse-client --password=clickhouse123 < init-scripts/02-create-datalake-tables.sql"
echo ""
echo "  2. Query the data lake:"
echo "     docker exec -i clickhouse clickhouse-client --password=clickhouse123 < queries/05-datalake-queries.sql"
echo ""

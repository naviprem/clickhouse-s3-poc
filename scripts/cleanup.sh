#!/bin/bash

echo "=========================================="
echo "ClickHouse S3 PoC - Cleanup Script"
echo "=========================================="
echo ""

# Colors
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m'

echo -e "${YELLOW}This will stop all containers and remove data.${NC}"
read -p "Continue? (y/N): " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Cleanup cancelled."
    exit 0
fi

echo ""
echo -e "${RED}Stopping and removing containers...${NC}"
docker-compose down

echo ""
read -p "Remove volumes (S3 data)? (y/N): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    docker-compose down -v
    echo -e "${GREEN}✓ Volumes removed${NC}"
fi

echo ""
read -p "Remove generated CSV files? (y/N): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    rm -f sample-data/*.csv
    echo -e "${GREEN}✓ CSV files removed${NC}"
fi

echo ""
echo -e "${GREEN}Cleanup complete!${NC}"

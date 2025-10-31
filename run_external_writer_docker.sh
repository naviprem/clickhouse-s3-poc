#!/bin/bash
# Run the external writer using Docker (no local Python packages needed)

docker run --rm \
  --network clickhouse-s3-poc_clickhouse-network \
  -v $(pwd)/external_writer.py:/app/external_writer.py \
  python:3.11-slim \
  bash -c "
    pip install --quiet boto3 pandas pyarrow && \
    cd /app && \
    python external_writer.py
  "

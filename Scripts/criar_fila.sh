#!/usr/bin/env bash
set -euo pipefail

export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
ENDPOINT=http://localhost:9324

aws sqs create-queue \
  --queue-name guias \
  --attributes VisibilityTimeout=15 \
  --endpoint-url "$ENDPOINT" 

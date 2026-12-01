#!/usr/bin/env bash
set -euo pipefail

export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
ENDPOINT=http://localhost:9324

DLQ_URL=$(aws sqs create-queue --queue-name guias-dlq \
  --endpoint-url "$ENDPOINT" --query QueueUrl --output text)

DLQ_ARN=$(aws sqs get-queue-attributes --queue-url "$DLQ_URL" \
  --attribute-names QueueArn --endpoint-url "$ENDPOINT" \
  --query Attributes.QueueArn --output text)

REDRIVE="{\"deadLetterTargetArn\":\"$DLQ_ARN\",\"maxReceiveCount\":\"3\"}"

aws sqs create-queue --queue-name guias \
  --attributes "{\"VisibilityTimeout\":\"15\",\"RedrivePolicy\":$(printf '%s' "$REDRIVE" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')}" \
  --endpoint-url "$ENDPOINT"

echo "Conferir a DLQ depois de ~45s:"
echo "aws sqs receive-message --queue-url $DLQ_URL --endpoint-url $ENDPOINT"

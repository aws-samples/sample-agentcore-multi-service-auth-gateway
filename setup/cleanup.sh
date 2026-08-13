#!/bin/bash
# Step: tear down. Delete targets first, then the gateway.
# Prereq: source ../config.env  (GATEWAY_ID, AWS_REGION)

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${GATEWAY_ID:?set in config.env}" "${AWS_REGION:?}"

echo "== current targets =="
aws bedrock-agentcore-control list-gateway-targets \
  --gateway-id "${GATEWAY_ID}" --region "${AWS_REGION}"

echo ""
echo "Delete each target (uncomment and fill TARGET_ID), then the gateway:"
echo "  aws bedrock-agentcore-control delete-gateway-target --gateway-id ${GATEWAY_ID} --target-id <TARGET_ID> --region ${AWS_REGION}"
echo "  aws bedrock-agentcore-control delete-gateway --gateway-id ${GATEWAY_ID} --region ${AWS_REGION}"
echo ""
echo "Confirm removal (gateway should be absent):"
echo "  aws bedrock-agentcore-control list-gateways --region ${AWS_REGION}"
echo ""
echo "Note: deleting a target does NOT delete the underlying runtime. Remove runtimes separately."

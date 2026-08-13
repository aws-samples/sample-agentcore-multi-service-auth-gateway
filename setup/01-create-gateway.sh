#!/bin/bash
# Step: create the AgentCore Gateway (MCP 2025-11-25 + Cognito CUSTOM_JWT inbound).
# Prereq: source ../config.env  (ACCOUNT_ID, AWS_REGION, GATEWAY_SERVICE_ROLE, POOL_ID, CLIENT_ID)
# After it runs, copy the returned gateway id into config.env as GATEWAY_ID.

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${ACCOUNT_ID:?set in config.env}" "${AWS_REGION:?}" "${GATEWAY_SERVICE_ROLE:?}" "${POOL_ID:?}" "${CLIENT_ID:?}"

aws bedrock-agentcore-control create-gateway \
  --name multi-auth-gateway \
  --protocol-type MCP \
  --protocol-configuration '{"mcp":{"supportedVersions":["2025-11-25"]}}' \
  --role-arn "arn:aws:iam::${ACCOUNT_ID}:role/${GATEWAY_SERVICE_ROLE}" \
  --authorizer-type CUSTOM_JWT \
  --authorizer-configuration "{\"customJWTAuthorizer\":{\"discoveryUrl\":\"https://cognito-idp.${AWS_REGION}.amazonaws.com/${POOL_ID}/.well-known/openid-configuration\",\"allowedClients\":[\"${CLIENT_ID}\"]}}" \
  --region "${AWS_REGION}"

echo ">> Copy the gateway id from the output above into config.env as GATEWAY_ID."

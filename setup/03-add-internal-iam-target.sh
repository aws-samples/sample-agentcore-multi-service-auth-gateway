#!/bin/bash
# Step: add the internal runtime target using IAM (gateway service role / SigV4).
# Prereq: source ../config.env  (GATEWAY_ID, AWS_REGION, INTERNAL_RUNTIME_ARN)
# No OAuth/user credentials for this target.

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${GATEWAY_ID:?set in config.env}" "${AWS_REGION:?}" "${INTERNAL_RUNTIME_ARN:?}"

# The MCP endpoint needs the runtime ARN URL-encoded.
ENC_ARN=$(python3 -c "import urllib.parse,os;print(urllib.parse.quote(os.environ['INTERNAL_RUNTIME_ARN'],safe=''))")

aws bedrock-agentcore-control create-gateway-target \
  --gateway-id "${GATEWAY_ID}" \
  --name internal-iam-target \
  --target-configuration "{\"mcp\":{\"mcpServer\":{\"endpoint\":\"https://bedrock-agentcore.${AWS_REGION}.amazonaws.com/runtimes/${ENC_ARN}/invocations?qualifier=DEFAULT\"}}}" \
  --credential-provider-configurations '[{"credentialProviderType":"GATEWAY_IAM_ROLE","credentialProvider":{"iamCredentialProvider":{"service":"bedrock-agentcore"}}}]' \
  --region "${AWS_REGION}"

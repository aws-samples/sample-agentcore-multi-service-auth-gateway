#!/bin/bash
# Step: add the CI/CD target using 2LO / client credentials (machine-to-machine).
# Prereq: source ../config.env  (GATEWAY_ID, ACCOUNT_ID, AWS_REGION, M2M_PROVIDER_NAME, CICD_RUNTIME_ARN)
#
# You must first create a Cognito M2M pool (resource server + scope cicd-api/build,
# app client with secret) and an AgentCore Identity OAuth provider (CustomOAuth2)
# wired to that pool's token endpoint.

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${GATEWAY_ID:?set in config.env}" "${ACCOUNT_ID:?}" "${AWS_REGION:?}" "${M2M_PROVIDER_NAME:?}" "${CICD_RUNTIME_ARN:?}"

ENC_ARN=$(python3 -c "import urllib.parse,os;print(urllib.parse.quote(os.environ['CICD_RUNTIME_ARN'],safe=''))")

aws bedrock-agentcore-control create-gateway-target \
  --gateway-id "${GATEWAY_ID}" \
  --name cicd-2lo-target \
  --target-configuration "{\"mcp\":{\"mcpServer\":{\"endpoint\":\"https://bedrock-agentcore.${AWS_REGION}.amazonaws.com/runtimes/${ENC_ARN}/invocations?qualifier=DEFAULT\"}}}" \
  --credential-provider-configurations "[{\"credentialProviderType\":\"OAUTH\",\"credentialProvider\":{\"oauthCredentialProvider\":{\"providerArn\":\"arn:aws:bedrock-agentcore:${AWS_REGION}:${ACCOUNT_ID}:token-vault/default/oauth2credentialprovider/${M2M_PROVIDER_NAME}\",\"grantType\":\"CLIENT_CREDENTIALS\",\"scopes\":[\"cicd-api/build\"]}}}]" \
  --region "${AWS_REGION}"

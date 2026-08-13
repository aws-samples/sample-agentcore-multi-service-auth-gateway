#!/bin/bash
# Step: add the GitHub 3LO target (per-user OAuth / authorization code grant).
# Prereq: source ../config.env  (GATEWAY_ID, ACCOUNT_ID, AWS_REGION, GITHUB_PROVIDER_NAME)
#
# You must first create the GitHub OAuth App + AgentCore Identity OAuth provider.
# For that setup, and for the consent + session binding, follow the AWS sample:
#   https://github.com/awslabs/agentcore-samples
#     06-workshops/02-AgentCore-gateway/05-mcp-server-as-a-target/03-authorization-code-flow

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${GATEWAY_ID:?set in config.env}" "${ACCOUNT_ID:?}" "${AWS_REGION:?}" "${GITHUB_PROVIDER_NAME:?}"

aws bedrock-agentcore-control create-gateway-target \
  --gateway-id "${GATEWAY_ID}" \
  --name github-3lo-target \
  --target-configuration '{"mcp":{"mcpServer":{"endpoint":"https://api.githubcopilot.com/mcp/"}}}' \
  --credential-provider-configurations "[{\"credentialProviderType\":\"OAUTH\",\"credentialProvider\":{\"oauthCredentialProvider\":{\"providerArn\":\"arn:aws:bedrock-agentcore:${AWS_REGION}:${ACCOUNT_ID}:token-vault/default/oauth2credentialprovider/${GITHUB_PROVIDER_NAME}\",\"grantType\":\"AUTHORIZATION_CODE\",\"defaultReturnUrl\":\"http://localhost:8080/callback\",\"scopes\":[\"repo\",\"read:user\"]}}}]" \
  --region "${AWS_REGION}"

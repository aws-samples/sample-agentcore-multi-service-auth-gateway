#!/bin/bash
# Step: create (or update) the gateway service role — trust policy + permissions.
# Prereq: source ../config.env  (ACCOUNT_ID, AWS_REGION, GATEWAY_SERVICE_ROLE)
# Idempotent: creates the role if missing, otherwise updates its trust policy.

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${ACCOUNT_ID:?set in config.env}" "${AWS_REGION:?}" "${GATEWAY_SERVICE_ROLE:?}"

ROLE="${GATEWAY_SERVICE_ROLE}"

# Trust: allow the AgentCore service principal to assume the role, scoped to this
# account. Token Vault uses workload-identity-directory source ARNs, so we scope
# by service principal + account condition (region wildcard) rather than a narrow
# gateway ARN.
TRUST=$(cat <<JSON
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"bedrock-agentcore.amazonaws.com"},"Action":"sts:AssumeRole","Condition":{"StringEquals":{"aws:SourceAccount":"${ACCOUNT_ID}"},"ArnLike":{"aws:SourceArn":"arn:aws:bedrock-agentcore:${AWS_REGION}:${ACCOUNT_ID}:*"}}}]}
JSON
)

if aws iam get-role --role-name "$ROLE" >/dev/null 2>&1; then
  echo "Role ${ROLE} exists — updating trust policy."
  aws iam update-assume-role-policy --role-name "$ROLE" --policy-document "$TRUST"
else
  echo "Creating role ${ROLE}..."
  aws iam create-role --role-name "$ROLE" --assume-role-policy-document "$TRUST" >/dev/null
fi

# Permissions: the specific AgentCore data-plane actions the gateway uses at
# runtime — OAuth token retrieval from Token Vault, workload access tokens, and
# runtime invocation — scoped to bedrock-agentcore resources in this account/Region.
# sts:AssumeRole (scoped to this role's own ARN) lets the service vend the role's
# execution credentials; without it the gateway fails to obtain execution credentials.
aws iam put-role-policy \
  --role-name "$ROLE" \
  --policy-name AgentCoreAccess \
  --policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"bedrock-agentcore:GetResourceOauth2Token\",\"bedrock-agentcore:GetWorkloadAccessToken\",\"bedrock-agentcore:GetWorkloadAccessTokenForJWT\",\"bedrock-agentcore:GetWorkloadAccessTokenForUserId\",\"bedrock-agentcore:InvokeAgentRuntime\",\"bedrock-agentcore:InvokeAgentRuntimeForUser\"],\"Resource\":\"arn:aws:bedrock-agentcore:${AWS_REGION}:${ACCOUNT_ID}:*\"},{\"Effect\":\"Allow\",\"Action\":\"sts:AssumeRole\",\"Resource\":\"arn:aws:iam::${ACCOUNT_ID}:role/${ROLE}\"}]}"

# Secrets Manager read (OAuth credential providers stored as secrets).
aws iam put-role-policy \
  --role-name "$ROLE" \
  --policy-name SecretsManagerAccess \
  --policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"secretsmanager:GetSecretValue\",\"Resource\":\"arn:aws:secretsmanager:${AWS_REGION}:${ACCOUNT_ID}:secret:*\"}]}"

echo ""
echo "Role ready: arn:aws:iam::${ACCOUNT_ID}:role/${ROLE}"

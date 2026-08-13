#!/bin/bash
# Step: create the M2M Cognito pool for the CI/CD 2LO (client credentials) target.
# Prereq: source ../config.env  (AWS_REGION)
# Creates: user pool + hosted domain + resource server (scope cicd-api/build) +
#          app client WITH secret enabled for the client_credentials grant.
#
# After it runs, note the printed values. You will use the token endpoint,
# client id, and client secret when you create the AgentCore Identity OAuth
# credential provider (next step).

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${AWS_REGION:?set in config.env}"

# Domain prefix must be globally unique across all Cognito domains.
DOMAIN_PREFIX="${M2M_DOMAIN_PREFIX:-agentcore-m2m-$(date +%s)}"

echo "Creating M2M user pool in ${AWS_REGION}..."
M2M_POOL_ID=$(aws cognito-idp create-user-pool \
  --pool-name multi-auth-gateway-m2m \
  --region "$AWS_REGION" --query 'UserPool.Id' --output text)

echo "Creating hosted domain '${DOMAIN_PREFIX}' (needed for the token endpoint)..."
aws cognito-idp create-user-pool-domain \
  --domain "$DOMAIN_PREFIX" --user-pool-id "$M2M_POOL_ID" \
  --region "$AWS_REGION" >/dev/null

echo "Creating resource server 'cicd-api' with scope 'build'..."
aws cognito-idp create-resource-server \
  --user-pool-id "$M2M_POOL_ID" \
  --identifier cicd-api \
  --name "CICD API" \
  --scopes ScopeName=build,ScopeDescription="Trigger builds" \
  --region "$AWS_REGION" >/dev/null

echo "Creating M2M app client (with secret, client_credentials grant)..."
CLIENT_JSON=$(aws cognito-idp create-user-pool-client \
  --user-pool-id "$M2M_POOL_ID" \
  --client-name cicd-m2m-client \
  --generate-secret \
  --allowed-o-auth-flows client_credentials \
  --allowed-o-auth-scopes "cicd-api/build" \
  --allowed-o-auth-flows-user-pool-client \
  --region "$AWS_REGION" --output json)

M2M_CLIENT_ID=$(echo "$CLIENT_JSON" | python3 -c "import sys,json;print(json.load(sys.stdin)['UserPoolClient']['ClientId'])")
M2M_CLIENT_SECRET=$(echo "$CLIENT_JSON" | python3 -c "import sys,json;print(json.load(sys.stdin)['UserPoolClient']['ClientSecret'])")
TOKEN_ENDPOINT="https://${DOMAIN_PREFIX}.auth.${AWS_REGION}.amazoncognito.com/oauth2/token"

echo ""
echo "================ M2M DETAILS (for the credential provider) ================"
echo "M2M_POOL_ID       = ${M2M_POOL_ID}"
echo "M2M_DOMAIN_PREFIX = ${DOMAIN_PREFIX}"
echo "M2M_CLIENT_ID     = ${M2M_CLIENT_ID}"
echo "M2M_CLIENT_SECRET = ${M2M_CLIENT_SECRET}"
echo "SCOPE             = cicd-api/build"
echo "TOKEN_ENDPOINT    = ${TOKEN_ENDPOINT}"
echo "==========================================================================="
echo ""
echo "Next: create an AgentCore Identity OAuth credential provider (CustomOAuth2)"
echo "using the client id/secret, scope, and token endpoint above. Then set"
echo "M2M_PROVIDER_NAME in config.env."

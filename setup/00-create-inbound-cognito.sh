#!/bin/bash
# Step: create the INBOUND Cognito user pool for the gateway's JWT auth.
# Prereq: source ../config.env  (AWS_REGION)
# Uses USER_PASSWORD_AUTH (headless) so a token can be fetched with one CLI call.
#
# After it runs, copy the printed POOL_ID and CLIENT_ID into config.env.

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${AWS_REGION:?set in config.env}"

USER_NAME="${INBOUND_USER:-demo}"
: "${INBOUND_PASSWORD:?set INBOUND_PASSWORD in config.env (min 8 chars; upper, lower, number, symbol)}"
USER_PASSWORD="${INBOUND_PASSWORD}"

echo "Creating inbound user pool in ${AWS_REGION}..."
POOL_ID=$(aws cognito-idp create-user-pool \
  --pool-name multi-auth-gateway-inbound \
  --region "$AWS_REGION" --query 'UserPool.Id' --output text)

echo "Creating app client (USER_PASSWORD_AUTH, no secret)..."
CLIENT_ID=$(aws cognito-idp create-user-pool-client \
  --user-pool-id "$POOL_ID" \
  --client-name gateway-inbound-client \
  --no-generate-secret \
  --explicit-auth-flows ALLOW_USER_PASSWORD_AUTH ALLOW_REFRESH_TOKEN_AUTH \
  --region "$AWS_REGION" --query 'UserPoolClient.ClientId' --output text)

echo "Creating test user '${USER_NAME}'..."
aws cognito-idp admin-create-user \
  --user-pool-id "$POOL_ID" --username "$USER_NAME" \
  --message-action SUPPRESS --region "$AWS_REGION" >/dev/null
aws cognito-idp admin-set-user-password \
  --user-pool-id "$POOL_ID" --username "$USER_NAME" \
  --password "$USER_PASSWORD" --permanent --region "$AWS_REGION"

echo ""
echo "================ ADD THESE TO config.env ================"
echo "export POOL_ID=${POOL_ID}"
echo "export CLIENT_ID=${CLIENT_ID}"
echo "========================================================="
echo ""
echo "Sanity check — fetch an access token:"
echo "  aws cognito-idp initiate-auth --auth-flow USER_PASSWORD_AUTH \\"
echo "    --client-id ${CLIENT_ID} \\"
echo "    --auth-parameters USERNAME=${USER_NAME},PASSWORD='${USER_PASSWORD}' \\"
echo "    --region ${AWS_REGION} --query 'AuthenticationResult.AccessToken' --output text"

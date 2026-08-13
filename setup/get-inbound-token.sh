#!/bin/bash
# Helper: fetch an inbound access token (the gateway Bearer) via USER_PASSWORD_AUTH.
# Prereq: source ../config.env  (AWS_REGION, CLIENT_ID)
# Usage:  ./get-inbound-token.sh   ->  prints the access token (eyJ...)

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${AWS_REGION:?set in config.env}" "${CLIENT_ID:?set in config.env}"

USER_NAME="${INBOUND_USER:-demo}"
: "${INBOUND_PASSWORD:?set INBOUND_PASSWORD in config.env}"
USER_PASSWORD="${INBOUND_PASSWORD}"

aws cognito-idp initiate-auth \
  --auth-flow USER_PASSWORD_AUTH \
  --client-id "$CLIENT_ID" \
  --auth-parameters "USERNAME=${USER_NAME},PASSWORD=${USER_PASSWORD}" \
  --region "$AWS_REGION" \
  --query 'AuthenticationResult.AccessToken' --output text

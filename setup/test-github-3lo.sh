#!/bin/bash
# Test the GitHub 3LO target end-to-end using ONE inbound token for both the
# get_me call and the per-user binding (avoids the two-token "Invalid or expired
# session" problem). No listener needed: AgentCore Identity completes the token
# exchange at its own callback before the localhost redirect, so a CLI bind right
# after consent is sufficient.
#
# Flow: fetch token -> call get_me -> if elicited, print the auth URL -> you
# consent in the browser -> press Enter -> bind with the SAME token -> retry.

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"

: "${AWS_REGION:?set in config.env}" "${GATEWAY_ID:?set in config.env}"

GATEWAY_URL="https://${GATEWAY_ID}.gateway.bedrock-agentcore.${AWS_REGION}.amazonaws.com/mcp"
BEARER="$("$_HERE/get-inbound-token.sh")"

get_me() {
  curl -s -X POST "$GATEWAY_URL" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer ${BEARER}" \
    -H "mcp-protocol-version: 2025-11-25" \
    -d '{"jsonrpc":"2.0","method":"tools/call","id":4,"params":{"name":"github-3lo-target___get_me","arguments":{}}}'
}

echo "== calling github-3lo-target___get_me =="
RESP="$(get_me)"

URL="$(echo "$RESP" | python3 -c "import sys,json
try:
    d=json.load(sys.stdin)
    print(d['error']['data']['elicitations'][0]['url'])
except Exception:
    print('')")"

if [ -z "$URL" ]; then
  echo "No elicitation — you appear to be already bound. Result:"
  echo "$RESP" | python3 -m json.tool
  exit 0
fi

SESSION_URI="$(python3 -c "
from urllib.parse import urlparse, parse_qs, unquote
q = parse_qs(urlparse('''$URL''').query)
print(unquote(q['request_uri'][0]))")"

echo ""
echo "1) Open this URL in your browser and complete GitHub consent"
echo "   (a 'connection refused' page on redirect afterward is FINE):"
echo ""
echo "   $URL"
echo ""
read -r -p "2) Press Enter AFTER you've completed the GitHub consent... "

echo "== binding session (same token) =="
aws bedrock-agentcore complete-resource-token-auth \
  --user-identifier "userToken=${BEARER}" \
  --session-uri "${SESSION_URI}" \
  --region "${AWS_REGION}"

echo ""
echo "== retrying get_me =="
get_me | python3 -m json.tool

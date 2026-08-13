#!/bin/bash
# reauth-and-bind-github.sh — one-token 3LO recovery.
# Forces a fresh per-user authorization (flushes a stale/stuck cached token via
# forceAuthentication), lets you consent, then binds with the SAME inbound token and retries.
# This avoids the two-token "Invalid or expired session" problem: get_me and the bind use ONE token.
#
# Prereq: the github-3lo-target must be READY (tools cached). If it's Failed/needs-auth, synchronize
# it first (console Authorize or synchronize-gateway-targets) so the tool is known.
#
# Usage: ./setup/reauth-and-bind-github.sh [TOOL_NAME] [RETURN_URL]
set -euo pipefail
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${AWS_REGION:?set in config.env}" "${GATEWAY_ID:?set in config.env}"

GW="https://${GATEWAY_ID}.gateway.bedrock-agentcore.${AWS_REGION}.amazonaws.com/mcp"
TOOL="${1:-github-3lo-target___get_me}"
RETURN_URL="${2:-https://localhost}"

# ONE token for the whole flow.
BEARER="$("$_HERE/get-inbound-token.sh")"
[ -n "${BEARER:-}" ] || { echo "no inbound token" >&2; exit 1; }

call() {  # $1 = extra params fragment (e.g. the _meta block) or empty
  curl -s -X POST "$GW" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer ${BEARER}" \
    -H "mcp-protocol-version: 2025-11-25" \
    -d '{"jsonrpc":"2.0","method":"tools/call","id":4,"params":{"name":"'"$TOOL"'","arguments":{}'"$1"'}}'
}

FORCE_META=',"_meta":{"aws.bedrock-agentcore.gateway/credentialProviderConfiguration":{"oauthCredentialProvider":{"returnUrl":"'"$RETURN_URL"'","forceAuthentication":true}}}'

echo "== get_me (forceAuthentication=true) =="
RESP="$(call "$FORCE_META")"
URL="$(echo "$RESP" | python3 -c "import sys,json
try: print(json.load(sys.stdin)['error']['data']['elicitations'][0]['url'])
except Exception: print('')")"

if [ -z "$URL" ]; then
  echo "No elicitation returned. Raw response:"
  echo "$RESP" | python3 -m json.tool || echo "$RESP"
  echo "(If this is 'Unknown tool', the target isn't READY — synchronize it first.)"
  exit 0
fi

SID="$(python3 -c "from urllib.parse import urlparse,parse_qs,unquote; print(unquote(parse_qs(urlparse('''$URL''').query)['request_uri'][0]))")"
echo ""
echo "1) Open this URL and complete GitHub consent (a 'connection refused' page on redirect is FINE):"
echo ""
echo "   $URL"
echo ""
read -r -p "2) Press Enter AFTER you've completed the GitHub consent... "

echo "== binding session (same token) =="
aws bedrock-agentcore complete-resource-token-auth \
  --user-identifier "userToken=${BEARER}" \
  --session-uri "${SID}" \
  --region "${AWS_REGION}"

echo ""
echo "== retry get_me =="
call "" | python3 -m json.tool

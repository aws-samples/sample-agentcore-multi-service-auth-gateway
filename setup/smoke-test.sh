#!/bin/bash
# Smoke test: list tools and call the IAM + 2LO tools through the gateway.
# Prereq: source ../config.env  (AWS_REGION, GATEWAY_ID, CLIENT_ID)
# Uses get-inbound-token.sh for a fresh Bearer.

set -euo pipefail

# Auto-load config.env from the repo root (no need to `source` it manually).
_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
: "${AWS_REGION:?set in config.env}" "${GATEWAY_ID:?}"

HERE="$(cd "$(dirname "$0")" && pwd)"
GATEWAY_URL="https://${GATEWAY_ID}.gateway.bedrock-agentcore.${AWS_REGION}.amazonaws.com/mcp"
BEARER="$("${HERE}/get-inbound-token.sh")"

call() {
  curl -s -X POST "$GATEWAY_URL" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer ${BEARER}" \
    -H "mcp-protocol-version: 2025-11-25" \
    -d "$1" | python3 -m json.tool
}

echo "== tools/list =="
call '{"jsonrpc":"2.0","method":"tools/list","id":1}'

echo ""
echo "== tools/call: internal-iam-target___hello (IAM) =="
call '{"jsonrpc":"2.0","method":"tools/call","id":2,"params":{"name":"internal-iam-target___hello","arguments":{"name":"developer"}}}'

echo ""
echo "== tools/call: cicd-2lo-target___trigger_build (2LO) =="
call '{"jsonrpc":"2.0","method":"tools/call","id":3,"params":{"name":"cicd-2lo-target___trigger_build","arguments":{"repo_name":"my-app"}}}'

echo ""
echo "== (optional) GitHub 3LO — will elicit auth on first call =="
echo "   Uncomment below once the github-3lo-target is added:"
echo '   call '"'"'{"jsonrpc":"2.0","method":"tools/call","id":4,"params":{"name":"github-3lo-target___get_me","arguments":{}}}'"'"''

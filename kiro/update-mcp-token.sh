#!/bin/bash
# Refresh the inbound Cognito bearer token and write it into a Kiro mcp.json
# entry for this gateway. One command — no browser (headless USER_PASSWORD_AUTH).
#
# Prereq: source-free — auto-loads ../config.env (AWS_REGION, GATEWAY_ID, CLIENT_ID).
# Creates the "agentcore-gateway" entry if it doesn't exist, otherwise just
# updates its Bearer token (with a timestamped backup of mcp.json).
#
# Usage:
#   ./kiro/update-mcp-token.sh                        # writes to ~/.kiro/settings/mcp.json (Kiro)
#   MCP_CONFIG_PATH=~/.claude.json ./kiro/update-mcp-token.sh    # Claude Code
#   MCP_CONFIG_PATH=~/.cursor/mcp.json ./kiro/update-mcp-token.sh # Cursor
#
# Updates ONE config file per run (the one you point at). All three agents share
# the same {"mcpServers": {...}} schema, so the same updater works for each.
# Inbound Cognito tokens expire (~1 hour); re-run this to refresh, then reload the agent.

set -euo pipefail

_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"

: "${AWS_REGION:?set in config.env}" "${GATEWAY_ID:?set in config.env}" "${CLIENT_ID:?set in config.env}"

GATEWAY_URL="https://${GATEWAY_ID}.gateway.bedrock-agentcore.${AWS_REGION}.amazonaws.com/mcp"
MCP_PATH="${MCP_CONFIG_PATH:-$HOME/.kiro/settings/mcp.json}"

echo "Fetching a fresh inbound token..."
TOKEN="$("$_HERE/../setup/get-inbound-token.sh")"

echo "Writing token into ${MCP_PATH} (server 'agentcore-gateway')..."
python3 "$_HERE/kiro_token.py" \
  --token "$TOKEN" \
  --path "$MCP_PATH" \
  --server-name agentcore-gateway \
  --gateway-url "$GATEWAY_URL" \
  --protocol-version 2025-11-25

echo ""
echo "Done. Reload/restart Kiro so it picks up the new token."
echo "Then prompt: \"say hello to developer, trigger a build for my-app, and tell me my GitHub username\""

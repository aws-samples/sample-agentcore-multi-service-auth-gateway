#!/bin/bash
# Complete a GitHub 3LO (per-user) authorization by binding a session to the current user.
#
# It reads the inbound Bearer from your Kiro mcp.json (the SAME token that must have
# initiated the auth) and calls complete-resource-token-auth with the session URI you
# got from the OAuth redirect (…/callback?session_id=urn:...). Sessions are short-lived,
# so run this promptly after authorizing.
#
# Usage:
#   ./setup/bind_user_session.sh "urn:ietf:params:oauth:request_uri:XXXX"
#   ./setup/bind_user_session.sh "http://localhost:8080/callback?session_id=urn%3A..."  # full redirect URL works too
#
# Env overrides:
#   MCP_CONFIG_PATH   (default ~/.kiro/settings/mcp.json)
#   MCP_SERVER_NAME   (default agentcore-gateway)
#   AWS_REGION        (auto-loaded from ../config.env; default us-east-2)

set -euo pipefail

_HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$_HERE/../config.env" ] && . "$_HERE/../config.env"
REGION="${AWS_REGION:-us-east-2}"
MCP_PATH="${MCP_CONFIG_PATH:-$HOME/.kiro/settings/mcp.json}"
SERVER_NAME="${MCP_SERVER_NAME:-agentcore-gateway}"

if [ "$#" -lt 1 ] || [ -z "${1:-}" ]; then
  echo "Usage: $0 <session-uri | full-redirect-url>" >&2
  echo "  e.g. $0 \"urn:ietf:params:oauth:request_uri:XXXX\"" >&2
  exit 1
fi

SESSION_ARG="$1"

# If a full redirect URL was passed, extract the session_id value.
case "$SESSION_ARG" in
  *session_id=*) SESSION_ARG="${SESSION_ARG#*session_id=}"; SESSION_ARG="${SESSION_ARG%%&*}" ;;
esac

# URL-decode the two escapes that appear in these URNs (%3A -> :, %2F -> /).
SESSION_URI="$(printf '%s' "$SESSION_ARG" | sed -e 's/%3[Aa]/:/g' -e 's/%2[Ff]/\//g')"

# Read the current Bearer from mcp.json (same token Kiro is using).
BEARER="$(python3 -c "import json,os;d=json.load(open(os.path.expanduser('$MCP_PATH')));print(d['mcpServers']['$SERVER_NAME']['headers']['Authorization'].split()[1])")"
if [ -z "${BEARER:-}" ]; then
  echo "Could not read Bearer for '$SERVER_NAME' from $MCP_PATH" >&2
  exit 1
fi

echo "Binding session to current user via complete-resource-token-auth..."
echo "  region:      $REGION"
echo "  session-uri: $SESSION_URI"

aws bedrock-agentcore complete-resource-token-auth \
  --user-identifier "userToken=$BEARER" \
  --session-uri "$SESSION_URI" \
  --region "$REGION"

echo ""
echo "Done. Test in Kiro: \"tell me my GitHub username\" (should return your profile)."
echo "If you got 'Invalid or expired session', re-authorize the target for a fresh session_id and re-run promptly."

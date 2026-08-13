# Connect a coding agent (Kiro / Claude Code / Cursor)

Point your agent at the gateway's single MCP endpoint. The agent then discovers all tools across the
three targets and calls them; the gateway resolves IAM, 2LO, and 3LO transparently.

## 1. Add the gateway to your agent config

Use `mcp.json.example` as a template. For Kiro it goes in `~/.kiro/settings/mcp.json`; other agents use
their own MCP config file. Fill in your gateway URL and an inbound Cognito access token.

## 2. Refresh the token with one command (headless)

Because the inbound pool uses `USER_PASSWORD_AUTH`, you do **not** need a browser login. Just run:

```bash
./kiro/update-mcp-token.sh
```

This fetches a fresh inbound token and writes it into a single agent config file (creating the
`agentcore-gateway` entry if missing, with a timestamped backup). **By default it targets Kiro's
`~/.kiro/settings/mcp.json`.** It updates **one** file per run — point it at another agent's config with
`MCP_CONFIG_PATH`:

| Agent | Config file (typical) | Command |
| --- | --- | --- |
| Kiro | `~/.kiro/settings/mcp.json` | `./kiro/update-mcp-token.sh` |
| Claude Code | `~/.claude.json` | `MCP_CONFIG_PATH=~/.claude.json ./kiro/update-mcp-token.sh` |
| Cursor | `~/.cursor/mcp.json` | `MCP_CONFIG_PATH=~/.cursor/mcp.json ./kiro/update-mcp-token.sh` |

All three agents share the same `{"mcpServers": {...}}` schema, so the same updater works for each — run
it once per config you want to refresh. (Claude Code and Cursor also support project-level MCP configs,
which take precedence over the global one; verify your exact path.)

Inbound tokens expire (~1 hour) — re-run this and reload the agent to refresh.

> If your inbound pool instead uses the Cognito hosted UI (authorization code flow), the manual
> equivalent is: open the hosted-UI login URL, sign in, grab the `code` from the redirect, exchange it at
> `/oauth2/token`, and paste the `access_token` into `mcp.json`. The headless script above replaces all of
> that for `USER_PASSWORD_AUTH` clients.

## 3. Run the demo

Reload/restart your agent, then prompt:

> "Say hello to developer, trigger a build for my-app, and tell me my GitHub username."

- `hello` (IAM) and `trigger_build` (2LO) return immediately.
- `get_me` (GitHub 3LO) will show an authorization URL the first time (per-user consent). Complete the
  consent and binding once (see the 3LO section in the main README / `setup/test-github-3lo.sh`); after
  that it returns your GitHub profile without prompting.

## Files

- `mcp.json.example` — remote MCP server config template for the gateway.
- `update-mcp-token.sh` — fetch a fresh inbound token and write it into `mcp.json`.
- `kiro_token.py` — the updater used by the script (safe: timestamped backup, atomic write, upsert).

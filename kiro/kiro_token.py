#!/usr/bin/env python3
"""
Safely update the Bearer token for a remote MCP server entry in a Kiro
mcp.json file.

Design goals:
  * Non-destructive: always take a timestamped backup before writing.
  * Atomic: write to a temp file and os.replace() so a crash never leaves a
    half-written config.
  * Validating: parse the JSON first; refuse to write if it is malformed.
  * Upsert: if the server entry is missing, create it (requires gateway_url).

Can be used as a library (update_kiro_mcp_token) or from the command line:

    python kiro_token.py --token "<ACCESS_TOKEN>"
    python kiro_token.py --token "<ACCESS_TOKEN>" \
        --server-name agentcore-gateway \
        --gateway-url https://...gateway.../mcp
"""

from __future__ import annotations

import argparse
import datetime as _dt
import json
import os
import tempfile


DEFAULT_MCP_PATH = os.path.expanduser("~/.kiro/settings/mcp.json")
DEFAULT_SERVER_NAME = "agentcore-gateway"
DEFAULT_PROTOCOL_VERSION = "2025-11-25"


def update_kiro_mcp_token(
    token: str,
    path: str = DEFAULT_MCP_PATH,
    server_name: str = DEFAULT_SERVER_NAME,
    gateway_url: str | None = None,
    protocol_version: str = DEFAULT_PROTOCOL_VERSION,
    backup: bool = True,
) -> str:
    """
    Set headers.Authorization = "Bearer <token>" for the given MCP server entry.

    Returns a human-readable status string. Raises FileNotFoundError if the
    mcp.json does not exist, or ValueError if the server entry is missing and no
    gateway_url was supplied to create it.
    """
    if not token:
        raise ValueError("token is empty")

    if not os.path.exists(path):
        raise FileNotFoundError(
            f"{path} not found. Create it, or pass an explicit path."
        )

    with open(path, "r", encoding="utf-8") as fh:
        config = json.load(fh)  # raises JSONDecodeError if malformed

    servers = config.setdefault("mcpServers", {})
    entry = servers.get(server_name)
    url_warning = None

    if entry is None:
        # Create the entry. We need the gateway URL to do this.
        if not gateway_url:
            raise ValueError(
                f"Server '{server_name}' not found in {path} and no gateway_url "
                f"provided to create it. Add the entry manually or pass "
                f"gateway_url."
            )
        entry = {
            "url": gateway_url,
            "headers": {
                "Authorization": f"Bearer {token}",
                "mcp-protocol-version": protocol_version,
            },
        }
        servers[server_name] = entry
        action = f"created new '{server_name}' entry"
    else:
        headers = entry.setdefault("headers", {})
        headers["Authorization"] = f"Bearer {token}"
        headers.setdefault("mcp-protocol-version", protocol_version)
        action = f"updated Bearer token for '{server_name}'"
        # Non-destructive by design: we never rewrite an existing entry's url.
        # But if the caller passed a gateway_url that differs, the old url is
        # almost certainly stale (for example, you switched region or gateway),
        # so warn loudly instead of silently leaving a token/url mismatch.
        existing_url = entry.get("url")
        if gateway_url and existing_url and gateway_url != existing_url:
            url_warning = (
                "WARNING: refreshed the token but LEFT THE URL UNCHANGED, and it "
                "does not match the gateway url provided.\n"
                f"  existing url: {existing_url}\n"
                f"  provided url: {gateway_url}\n"
                "If you switched region or gateway, the token will not match this "
                f"url. Update the '{server_name}' url manually, or delete the entry "
                "and re-run to recreate it."
            )

    # Timestamped backup of the ORIGINAL file before writing.
    backup_path = None
    if backup:
        stamp = _dt.datetime.now().strftime("%Y%m%d-%H%M%S")
        backup_path = f"{path}.bak.{stamp}"
        with open(path, "r", encoding="utf-8") as orig, open(
            backup_path, "w", encoding="utf-8"
        ) as bfh:
            bfh.write(orig.read())

    # Atomic write: temp file in the same dir, then replace.
    directory = os.path.dirname(path) or "."
    fd, tmp = tempfile.mkstemp(dir=directory, suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as tfh:
            json.dump(config, tfh, indent=2)
            tfh.write("\n")
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)

    msg = f"{action} in {path}"
    if backup_path:
        msg += f" (backup: {backup_path})"
    if url_warning:
        msg += "\n" + url_warning
    return msg


def _cli() -> None:
    p = argparse.ArgumentParser(description="Update Kiro mcp.json Bearer token.")
    p.add_argument("--token", required=True, help="Access token (without 'Bearer ').")
    p.add_argument("--path", default=DEFAULT_MCP_PATH)
    p.add_argument("--server-name", default=DEFAULT_SERVER_NAME)
    p.add_argument("--gateway-url", default=None, help="Only needed to create a new entry.")
    p.add_argument("--protocol-version", default=DEFAULT_PROTOCOL_VERSION)
    p.add_argument("--no-backup", action="store_true")
    args = p.parse_args()

    msg = update_kiro_mcp_token(
        token=args.token,
        path=args.path,
        server_name=args.server_name,
        gateway_url=args.gateway_url,
        protocol_version=args.protocol_version,
        backup=not args.no_backup,
    )
    print(msg)


if __name__ == "__main__":
    _cli()

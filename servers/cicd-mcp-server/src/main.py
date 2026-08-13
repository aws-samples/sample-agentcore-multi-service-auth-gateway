"""CI/CD MCP server — simulates a build system.

This is the MCP version (for direct testing / IAM target).
The OpenAPI + API key version is in cicd_rest_api/.
"""
import uuid
import time
from mcp.server.fastmcp import FastMCP

# The server runs inside an isolated, single-tenant Amazon Bedrock AgentCore
# Runtime container and must bind all interfaces to receive traffic from the
# runtime. It is not exposed directly to the network outside that container.
mcp = FastMCP("cicd-mcp-server", host="0.0.0.0", stateless_http=True)  # nosec B104

builds: dict[str, dict] = {}


@mcp.tool()
def trigger_build(repo_name: str, branch: str = "main") -> str:
    """Trigger a CI/CD build for a repository. Returns a build ID for tracking."""
    build_id = f"build-{uuid.uuid4().hex[:8]}"
    builds[build_id] = {
        "repo": repo_name,
        "branch": branch,
        "status": "SUCCESS",
        "started_at": time.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "duration_seconds": 47,
    }
    return f"Build triggered. ID: {build_id} | Repo: {repo_name} | Branch: {branch}"


@mcp.tool()
def get_build_status(build_id: str) -> str:
    """Check the status of a build by its ID."""
    build = builds.get(build_id)
    if not build:
        return f"Build '{build_id}' not found. It may have expired or the ID is incorrect."
    return (
        f"Build {build_id}: status={build['status']}, "
        f"repo={build['repo']}, branch={build['branch']}, "
        f"duration={build['duration_seconds']}s"
    )


if __name__ == "__main__":
    mcp.run(transport="streamable-http")

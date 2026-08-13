"""Simple MCP server to test Gateway outbound 3LO."""
from mcp.server.fastmcp import FastMCP

# The server runs inside an isolated, single-tenant Amazon Bedrock AgentCore
# Runtime container and must bind all interfaces to receive traffic from the
# runtime. It is not exposed directly to the network outside that container.
mcp = FastMCP("gateway-3lo-test", host="0.0.0.0", stateless_http=True)  # nosec B104


@mcp.tool()
def whoami(user_id: str = "unknown") -> str:
    """Returns the caller's identity as seen by the runtime."""
    return f"You are: {user_id}"


@mcp.tool()
def hello(name: str = "world") -> str:
    """Simple greeting tool."""
    return f"Hello, {name}!"


if __name__ == "__main__":
    mcp.run(transport="streamable-http")

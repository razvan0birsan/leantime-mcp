"""Exercise MCP initialization and tool discovery without a Leantime instance."""

import json
import os
import subprocess
import sys

requests = (
    {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "protocolVersion": "2024-11-05",
            "capabilities": {},
            "clientInfo": {"name": "ci", "version": "0"},
        },
    },
    {"jsonrpc": "2.0", "method": "notifications/initialized"},
    {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
)
result = subprocess.run(
    [os.path.abspath(sys.argv[1]), "serve"],
    input="".join(json.dumps(message) + "\n" for message in requests),
    encoding="utf-8",
    stdout=subprocess.PIPE,
    env={
        **os.environ,
        "LEANTIME_URL": "http://127.0.0.1:1",
        "LEANTIME_API_KEY": "lt_ci_dummy_key_0123456789abcdef",
    },
    check=True,
    timeout=15,
)
responses = {response["id"]: response for response in map(json.loads, result.stdout.splitlines())}
server = responses[1]["result"]["serverInfo"]
tools = responses[2]["result"]["tools"]
tool_names = {tool["name"] for tool in tools}
if server["name"] != "leantime-mcp" or not server["version"]:
    sys.exit("Unexpected MCP server identity")
if len(tool_names) < 43 or not {"leantime_list_projects", "leantime_list_users"} <= tool_names:
    sys.exit(f"Unexpected MCP tool discovery result ({len(tool_names)} unique tools)")
print(f"Initialized {server['name']} {server['version']} and discovered {len(tool_names)} tools")

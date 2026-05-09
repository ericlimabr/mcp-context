# mcp-context — Frontend

Next.js application running on port **17801**. Serves as both the admin panel and the product interface for the mcp-context server.

## Admin side

- Manage projects: add, edit and remove local repository paths
- Manage credentials and API keys (stored encrypted)
- Trigger and monitor indexing per project

## Product side

- Dashboard with indexed projects overview, chunk counts and last indexing timestamps
- Search interface to manually test semantic queries against the codebase
- Chat UI connected to the MCP server

## Connections

| Service | URL |
|---|---|
| MCP Server | `http://localhost:17800` |
| Qdrant | `http://localhost:17810` |

## Running

```bash
# From the project root
make frontend

# Or directly
cd apps/frontend && npm run dev -- -p 17801
```

Access at: **http://localhost:17801**

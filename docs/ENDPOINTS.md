# Endpoints

Documentation of all endpoints available in the project, organized by service.

---

## MCP Server — `http://localhost:17800`

Implements the MCP protocol over HTTP/SSE. The endpoints below follow the [MCP 2025-11-25](https://modelcontextprotocol.io/specification/2025-11-25) specification.

### Transport

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/mcp` | Opens the SSE connection — server-to-client event channel |
| `POST` | `/mcp/messages?sessionId=<id>` | Sends JSON-RPC messages from client to server |

### MCP lifecycle (via JSON-RPC)

| JSON-RPC method | Direction | Description |
|---|---|---|
| `initialize` | client → server | Initial handshake, negotiates version and capabilities |
| `initialized` | client → server | Confirms the client is ready |
| `ping` | any | Checks if the connection is active |

### Tools (via JSON-RPC `tools/call`)

| Tool | Parameters | Description |
|---|---|---|
| `tools/list` | — | Lists all available tools with their schemas |
| `list_projects` | — | Returns the indexed and available projects |
| `search_codebase` | `query` (string), `project` (string), `top_k` (int, default: 5) | Semantic search in a project's code |
| `get_file` | `project` (string), `file_path` (string) | Returns the full content of a file |
| `get_git_status` | `project` (string), `log_limit` (int, default: 10) | Returns recent log and modified files |

### Resources (via JSON-RPC `resources/read`)

| JSON-RPC method | Description |
|---|---|
| `resources/list` | Lists all available resources |
| `resources/read` | Reads the content of a resource by URI |

| URI | Description |
|---|---|
| `context://global` | Content of the MCP server's `CONTEXT.md` |
| `context://decisions` | Content of `docs/DECISIONS.md` |
| `context://{project}` | `CONTEXT.md` of the specified project |
| `rules://{project}/{scope}` | `.ai-rules.md` of the scope within the project |

### Utilities

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/health` | Server status and Qdrant connection |

---

## Administrative Panel — `http://localhost:17801`

REST API of the configuration panel. All endpoints (except `/auth/login`) require authentication via session cookie.

### Authentication

| Method | Endpoint | Body | Description |
|---|---|---|---|
| `POST` | `/auth/login` | `{ password }` | Authenticates and creates session |
| `POST` | `/auth/logout` | — | Ends the session |
| `GET` | `/auth/me` | — | Returns current session status |

### Projects

| Method | Endpoint | Body | Description |
|---|---|---|---|
| `GET` | `/projects` | — | Lists all configured projects |
| `POST` | `/projects` | `{ name, path }` | Adds a new project |
| `PUT` | `/projects/{name}` | `{ path }` | Updates a project's path |
| `DELETE` | `/projects/{name}` | — | Removes a project |

### Indexing

| Method | Endpoint | Body | Description |
|---|---|---|---|
| `POST` | `/index/{project}` | — | Triggers reindexing of a project |
| `GET` | `/index/{project}/status` | — | Returns indexing status (last run, total chunks) |
| `DELETE` | `/index/{project}` | — | Removes the vector index of a project |

### Credentials

| Method | Endpoint | Body | Description |
|---|---|---|---|
| `GET` | `/credentials` | — | Lists configured integrations (without exposing values) |
| `PUT` | `/credentials/{key}` | `{ value }` | Creates or updates a credential |
| `DELETE` | `/credentials/{key}` | — | Removes a credential |

### Utilities

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/health` | Panel status and dependent services |

---

## Qdrant — `http://localhost:17810`

Native Qdrant REST API. Full reference at [qdrant.tech/documentation/interfaces](https://qdrant.tech/documentation/interfaces).

### Collections

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/collections` | Lists all collections |
| `GET` | `/collections/{name}` | Details of a collection (total vectors, configuration) |
| `PUT` | `/collections/{name}` | Creates a new collection |
| `DELETE` | `/collections/{name}` | Removes a collection and all its vectors |

### Points (vectors)

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/collections/{name}/points/{id}` | Returns a point by ID |
| `POST` | `/collections/{name}/points` | Inserts or updates points (upsert) |
| `POST` | `/collections/{name}/points/search` | Search by vector similarity |
| `POST` | `/collections/{name}/points/scroll` | Paginates all points in a collection |
| `POST` | `/collections/{name}/points/delete` | Removes points by ID or filter |
| `POST` | `/collections/{name}/points/count` | Counts points with optional filter |

**Example search with project filter:**

```json
POST /collections/codebase/points/search
{
  "vector": [0.1, 0.2, ...],
  "filter": {
    "must": [{ "key": "project", "match": { "value": "vector-leads" } }]
  },
  "limit": 5,
  "with_payload": true
}
```

### Snapshots (backup)

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/collections/{name}/snapshots` | Lists snapshots of a collection |
| `POST` | `/collections/{name}/snapshots` | Creates a new snapshot |
| `DELETE` | `/collections/{name}/snapshots/{snapshot}` | Removes a snapshot |

### Utilities

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/healthz` | Health check (used by Docker) |
| `GET` | `/metrics` | Metrics in Prometheus format |
| `GET` | `/telemetry` | Telemetry and usage information |

---

## Port reference

| Service | Port (dev / host) | Port (internal container) |
|---|---|---|
| MCP Server | `17800` | `17800` |
| Administrative panel | `17801` | `17801` |
| Frontend | `3000` | `3000` |
| Qdrant HTTP / REST | `17810` | `6333` |
| Qdrant gRPC | `17811` | `6334` |

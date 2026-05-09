# Architecture Documentation: Local MCP Server with Semantic RAG

> **Version:** 1.0 · **Status:** Under development · **Stack:** Python · FastAPI · Qdrant · Cloudflare Tunnel

---

## 1. Overview

This document describes the architecture of a local MCP (_Model Context Protocol_) server that acts as a bridge between code repositories on the developer's machine and external AI clients (Claude.ai, Gemini, etc.).

The system exposes the context of multiple projects through semantic vector search (RAG), allowing any MCP-compatible client to access code, documentation and architectural rules without the developer having to manually repass that context at each session.

```
┌─────────────────────────────────────────────────────┐
│                  AI Clients                         │
│         Claude.ai · Gemini · Claude Code            │
└────────────────────┬────────────────────────────────┘
                     │ HTTPS (MCP over HTTP/SSE)
┌────────────────────▼────────────────────────────────┐
│              Cloudflare Tunnel                       │
│         mcp.yourdomain.com  →  localhost:17800        │
└────────────────────┬────────────────────────────────┘
                     │ HTTP local
┌────────────────────▼────────────────────────────────┐
│           MCP Server (FastAPI)                       │
│   Tools · Resources · Admin Panel · Embeddings      │
└──────────┬─────────────────────────┬────────────────┘
           │                         │
┌──────────▼──────────┐   ┌──────────▼──────────────┐
│   Qdrant (Docker)   │   │   Local Repositories     │
│  Vector Database    │   │  ~/projects/vector-leads  │
│  Persisted on Disk  │   │  ~/projects/pricewatch    │
└─────────────────────┘   └──────────────────────────┘
```

---

## 2. Infrastructure and Connectivity

### 2.1 Backend — MCP Server (Python · FastAPI)

The core of the system is a Python server that implements the MCP protocol via HTTP/SSE transport, required by web clients such as Claude.ai.

**Responsibilities:**

- Orchestrate the lifecycle of _Tools_ (semantic search, file inspection, git status)
- Expose static _Resources_ such as `CONTEXT.md` and `.ai-rules.md` from each project
- Vectorize queries received from LLMs before querying Qdrant
- Manage sessions of multiple clients simultaneously

**Embeddings Engine (100% local):**

The embedding model is loaded into memory at server initialization via `sentence-transformers`. No query is sent to external services.

| Model | Best for | Size |
|---|---|---|
| `all-MiniLM-L6-v2` | Natural language, docs | ~80 MB |
| `jina-embeddings-v2-base-code` | Mixed source code | ~160 MB |

Recommended for this project: `jina-embeddings-v2-base-code`, given the query profile over code.

---

### 2.2 External Connectivity — Cloudflare Tunnel

Web AI clients require publicly accessible HTTPS endpoints. Cloudflare Tunnel resolves this without opening ports in the router or configuring NAT.

**Network flow:**

```
Claude.ai  →  mcp.yourdomain.com (Cloudflare Edge)
                        ↓  encrypted tunnel
               cloudflared (local daemon)
                        ↓  HTTP
               localhost:17800 (FastAPI)
```

**Permanent tunnel configuration** (`~/.cloudflared/config.yml`):

```yaml
tunnel: <tunnel-id>
credentials-file: ~/.cloudflared/<id>.json

ingress:
  - hostname: mcp.yourdomain.com
    service: http://localhost:17800
  - service: http_status:404
```

**Access layer (Cloudflare Access):** recommended to enable authentication via email or token at the Cloudflare edge, before the request even reaches FastAPI. Free for personal use.

---

### 2.3 Administrative Panel (Control Plane)

Web interface separate from the operational MCP server, protected by its own authentication. Its purpose is to configure the server without manually editing files.

**Features:**

- **Projects:** map absolute paths of local repositories (`/home/eric/projects/vector-leads`)
- **Credentials:** inject tokens from external integrations (GitHub, etc.) without exposing them in code
- **Indexing:** trigger and monitor the vector reindexing process per project
- **Status:** view which projects are indexed, when they were last updated and how many chunks they contain

The panel writes to a local configuration file (`config.json`) that the MCP server reads on startup. Credentials are stored encrypted on disk.

---

## 3. Memory Engine and Semantic Search

### 3.1 Vector Storage — Qdrant

Qdrant runs in a Docker container with a volume persisted on disk, surviving the container lifecycle.

```yaml
# docker-compose.yml
services:
  qdrant:
    image: qdrant/qdrant
    ports:
      - "17810:6333"
      - "17811:6334"
    volumes:
      - ./qdrant_data:/qdrant/storage
```

**Structure of each indexed vector:**

| Field | Type | Description |
|---|---|---|
| `vector` | float[] | Chunk embedding (768 dims) |
| `project` | string | E.g.: `vector-leads` |
| `file_path` | string | Absolute path of the file |
| `file_name` | string | E.g.: `worker.go` |
| `language` | string | `go`, `python`, `tsx` |
| `chunk_index` | int | Position of the chunk in the file |
| `content` | string | Raw text of the chunk |
| `ai_rules` | string | Content of the `.ai-rules.md` for the scope |

The `ai_rules` field is embedded as metadata in each chunk, ensuring that the correct architectural rules always accompany the corresponding code.

---

### 3.2 Ingestion Phase (Indexing)

The indexing worker is triggered by the administrative panel and can be scheduled via cron.

```
For each configured project:
  1. Map directory tree (excluding .gitignore, node_modules, etc.)
  2. Load .ai-rules.md from the subfolder scope
  3. Split files into chunks (~50 lines, respecting function scopes)
  4. Generate embedding for each chunk via sentence-transformers
  5. Upsert into Qdrant with full metadata
  6. Update indexing timestamp in config.json
```

---

### 3.3 Search Cycle (Real Time)

```
LLM calls:  search_codebase("How does data extraction work in the worker?")
                │
                ▼
        FastAPI receives the query
                │
                ▼
        Embedding model generates query vector
                │
                ▼
        Qdrant: nearest neighbors by cosine similarity
        Filter: project = "vector-leads"
                │
                ▼
        Top-5 chunks returned with metadata
                │
                ▼
        FastAPI formats and returns to LLM (~300 lines vs ~3,000 without RAG)
```

**Estimated token savings:** ~85–90% in projects with more than 5,000 lines, compared to injecting the entire codebase into context.

---

## 4. MCP Tools Contract

These are the tools exposed by the server to the LLM. Each tool has a name, description and input/output schema defined at MCP handshake time.

### `search_codebase`
Semantic search in a project's code.

```json
{
  "name": "search_codebase",
  "description": "Semantic search across a project's codebase. Returns the most relevant code chunks for the given query.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "query":   { "type": "string", "description": "Natural language question about the code" },
      "project": { "type": "string", "description": "Project name as configured in the server" },
      "top_k":   { "type": "integer", "default": 5, "description": "Number of chunks to return" }
    },
    "required": ["query", "project"]
  }
}
```

### `list_projects`
Lists the available and indexed projects on the server.

```json
{
  "name": "list_projects",
  "description": "Returns all projects currently indexed and available for querying.",
  "inputSchema": { "type": "object", "properties": {} }
}
```

### `get_file`
Returns the full content of a specific file.

```json
{
  "name": "get_file",
  "description": "Returns the full content of a specific file within a project.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "project":   { "type": "string" },
      "file_path": { "type": "string", "description": "Relative path within the project" }
    },
    "required": ["project", "file_path"]
  }
}
```

### `get_git_status`
Returns the recent log and modified files of a project.

```json
{
  "name": "get_git_status",
  "description": "Returns recent git log and uncommitted changes for a project.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "project":    { "type": "string" },
      "log_limit":  { "type": "integer", "default": 10 }
    },
    "required": ["project"]
  }
}
```

---

## 5. Repository Topology

### 5.1 Canonical Project Structure

```
my-project/
├── .ai/
│   ├── skills/
│   │   ├── code-reviewer.md      # Code review instructions
│   │   └── terse-output.md       # Skill for concise responses
│   ├── global-rules.md           # Global project rules
│   └── overrides.local.md        # Local overrides (ignored by Git)
├── docs/
│   ├── adr/                      # Architecture Decision Records
│   ├── api/                      # API documentation
│   └── infra/                    # Diagrams and infra docs
├── apps/
│   ├── web-frontend/
│   │   ├── .ai-rules.md          # Next.js/TSX specific rules
│   │   └── package.json
│   ├── core-api/
│   │   ├── .ai-rules.md          # Python/FastAPI specific rules
│   │   └── main.py
│   └── worker-service/
│       ├── .ai-rules.md          # Go specific rules
│       └── main.go
├── CONTEXT.md                    # Project summary for the LLM
├── docker-compose.yml
└── README.md
```

---

### 5.2 AI Behavior Pillars

**Scope Isolation (_Path-Scoped Rules_)**

The `.ai-rules.md` files within each subfolder precisely delimit the context. During indexing, the worker embeds the content of the nearest `.ai-rules.md` as metadata in each chunk of that subfolder.

Result: when searching about Go code in `/apps/worker-service/`, the LLM automatically receives the Go rules — without contamination from Next.js or Python rules.

**On-Demand Loading (_Skills_)**

The files in `.ai/skills/` are not proactively injected. They are served by the MCP server only when the LLM invokes a specific tool that references them, preserving the context window for the code that matters.

**Local Overrides**

The `.ai/overrides.local.md` file records machine-specific settings: local service ports, `/etc/hosts` entries, proxy settings. Git ignores this file via `.gitignore`, but the MCP server reads it and injects it when relevant for debugging local infrastructure issues.

---

## 6. Security

| Layer | Mechanism |
|---|---|
| Network edge | Cloudflare Access (email/token authentication before reaching the server) |
| Admin panel | Own authentication with password, session via signed cookie |
| Credentials on disk | Encrypted with a key derived from the panel password |
| File access | The server only reads paths explicitly configured in the panel |
| Logs | No query or code content is sent to external services |

---

## 7. Implementation Checklist

- [ ] FastAPI server with HTTP/SSE transport (MCP)
- [ ] Integration with `sentence-transformers` for local embeddings
- [ ] Qdrant via Docker with persisted volume
- [ ] Indexing worker with scope-based chunking
- [ ] Tools: `search_codebase`, `list_projects`, `get_file`, `get_git_status`
- [ ] Resources: `CONTEXT.md` and `.ai-rules.md` per project
- [ ] Admin panel with authentication and project management
- [ ] Cloudflare Tunnel with permanent domain
- [ ] Cloudflare Access for edge authentication
- [ ] Tests with Claude Code (stdio) and Claude.ai (HTTP/SSE)

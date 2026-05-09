# Implementation Roadmap

> Each phase delivers something functional and testable before moving on to the next.
> Do not start a phase without validating the delivery of the previous one.

---

## Phase 1 — Vector Foundation

**Goal:** Validate that semantic search works before building any server.

### Infrastructure
- [ ] Create `docker-compose.yml` with Qdrant and persisted volume
- [ ] Start Qdrant and confirm access at `http://localhost:17810`

### Indexer
- [ ] Create `indexer/chunker.py` — function-scope chunking logic (~50 lines)
- [ ] Create `indexer/qdrant_client.py` — upsert and search abstraction
- [ ] Create `indexer/worker.py` — map directory tree, load `.ai-rules.md` per scope, embed as metadata
- [ ] Implement ignored file filter (`.gitignore`, `node_modules`, binaries)

### Embeddings
- [ ] Create `server/embeddings.py` — loading of `jina-embeddings-v2-base-code` via `sentence-transformers`
- [ ] Confirm the model loads into memory without errors

### Phase 1 Validation
> Run the indexer on a real project, make a Python query directly against Qdrant and confirm the returned chunks are semantically relevant to the question.

```python
# Minimum expected test
results = qdrant.search("How does data extraction work?", project="vector-leads", top_k=5)
assert len(results) == 5
assert all(r.score > 0.7 for r in results)
```

---

## Phase 2 — Minimal MCP Server

**Goal:** Claude Code can connect via stdio and query local code.

### Server
- [ ] Create `server/main.py` — FastAPI with stdio transport for MCP
- [ ] Implement MCP handshake (`initialize`, `tools/list`)
- [ ] Create `server/tools/list_projects.py` — returns projects configured in `config.json`
- [ ] Create `server/tools/search_codebase.py` — receives query, vectorizes, queries Qdrant, returns chunks

### Configuration
- [ ] Create `config.json` with base structure (manually edited for now)
- [ ] Create `.gitignore` — exclude `config.json`, `qdrant_data/`, `overrides.local.md`, credentials, `__pycache__`

### Phase 2 Validation
> Add the server to Claude Code via `claude mcp add` and ask a question about a project indexed in Phase 1. The answer must reference real code snippets.

```bash
claude mcp add mcp-local python server/main.py
# In Claude Code:
# "How does the Vector Leads extraction worker work?"
```

---

## Phase 3 — Remote Connectivity

**Goal:** Claude.ai can connect to the server as an external MCP connector.

### HTTP/SSE Transport
- [ ] Add HTTP/SSE transport to FastAPI (parallel to existing stdio)
- [ ] Confirm the server responds correctly at `http://localhost:17800`

### Cloudflare Tunnel
- [ ] Install and authenticate `cloudflared`
- [ ] Create permanent tunnel and associate with `mcp.yourdomain.com`
- [ ] Configure `~/.cloudflared/config.yml`
- [ ] Confirm external access via `https://mcp.yourdomain.com`

### Phase 3 Validation
> Add `https://mcp.yourdomain.com` as an MCP connector in Claude.ai and ask the same question from Phase 2. The answer must be identical.

---

## Phase 4 — Administrative Panel

**Goal:** Manage projects and credentials without editing files or opening a terminal.

### Interface
- [ ] Create `admin/app.py` — separate FastAPI on port `17801`
- [ ] Password authentication with session via signed cookie
- [ ] Projects screen: add, edit and remove repository paths
- [ ] Credentials screen: external integration tokens (GitHub, etc.), encrypted on disk
- [ ] Indexing screen: trigger reindexing per project and display status (last indexing, total chunks)

### Integration
- [ ] Panel writes changes to `config.json` with encrypted credentials
- [ ] MCP server reloads `config.json` without requiring restart

### Phase 4 Validation
> Add a new project entirely through the panel, trigger indexing and query the new project via Claude.ai — without touching the terminal.

---

## Phase 5 — Refinements

**Goal:** Complete the tools, resources and automations planned in the architecture.

### Additional tools
- [ ] `get_file` — return full content of a specific file
- [ ] `get_git_status` — recent log and modified files of a project

### MCP Resources
- [ ] `context://global` — serve this `CONTEXT.md`
- [ ] `context://{project}` — serve the `CONTEXT.md` of each project
- [ ] `rules://{project}/{scope}` — serve `.ai-rules.md` per scope
- [ ] `context://decisions` — serve `docs/DECISIONS.md`

### Automation
- [ ] `post-commit` hook per project to trigger automatic reindexing after each commit
- [ ] Panel notification when the index is outdated relative to the last commit

### Security
- [ ] Enable Cloudflare Access at the edge (`mcp.yourdomain.com`)
- [ ] Confirm the server rejects requests without the Cloudflare authentication header

### Documentation
- [ ] Fill in `README.md` with complete setup instructions on a new machine
- [ ] Update "Indexed projects" section of `CONTEXT.md` via panel

---

## Quick port reference

| Service | Port |
|---|---|
| MCP Server (HTTP/SSE) | `17800` |
| Administrative panel | `17801` |
| Qdrant (API) | `17810` |
| Qdrant (gRPC) | `17811` |

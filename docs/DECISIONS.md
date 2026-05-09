# Architecture Decisions

> Record of technical choices for the local MCP server with semantic RAG.
> Each decision documents the context, alternatives considered and the reason for the choice.

---

## D-001 · Primary language: Python

**Decision:** Python as the language for the MCP server and the indexing worker.

**Context:** The choice of language directly affects the ease of integrating the embedding engine, the MCP SDK and the Qdrant client.

**Alternatives considered:**

| Language | Pros | Cons |
|---|---|---|
| Python | Best ML/embeddings ecosystem, official MCP SDK, native sentence-transformers | Lower speed than Go |
| Node.js | Official MCP SDK, mature async | Weak embeddings ecosystem |
| Go | Single binary, high performance | Unofficial MCP SDK, no sentence-transformers support |

**Reason for choice:** The local embedding engine (`sentence-transformers`) is the most critical component of the system and has native support only in Python. Giving that up to gain server performance is not worth it — the latency bottleneck is the Qdrant call, not FastAPI.

---

## D-002 · Server framework: FastAPI

**Decision:** FastAPI to implement the HTTP/SSE transport layer for MCP.

**Context:** MCP requires Server-Sent Events (SSE) support for web clients like Claude.ai and Gemini. The framework needs to handle multiple simultaneous connections asynchronously.

**Alternatives considered:** Flask (no native async), Django (unnecessary overhead), FastAPI (native async, simple SSE, typing with Pydantic).

**Reason for choice:** SSE and async are first-class citizens in FastAPI. Automatic schema validation via Pydantic also simplifies the definition of MCP Tools contracts.

---

## D-003 · Vector database: Qdrant

**Decision:** Qdrant running in a Docker container with volume persisted locally.

**Context:** The system needs an embeddable vector database, without dependency on external services, that supports metadata filtering (field `project`) at query time.

**Alternatives considered:**

| Database | Pros | Cons |
|---|---|---|
| Qdrant | Payload filtering, simple Docker, official Python client | Separate container |
| ChromaDB | Embeddable in Python process, zero infra | Limited metadata filtering |
| sqlite-vec | Everything in one SQLite file | Immature, no rich filtering |
| Pinecone | Managed, no ops | External service, cost, data leaves the machine |

**Reason for choice:** Filtering by `project` at query time is a non-negotiable requirement — without it, a query about Vector Leads could return chunks from Pricewatch. Qdrant is the only embeddable one that offers this robustly. The overhead of a Docker container is acceptable.

---

## D-004 · Embedding model: jina-embeddings-v2-base-code

**Decision:** `jina-embeddings-v2-base-code` via `sentence-transformers`, running 100% locally.

**Context:** The embedding model determines the quality of semantic search. The query profile is mixed: natural language questions about source code in Go, Python and TypeScript.

**Alternatives considered:**

| Model | Best for | Size |
|---|---|---|
| `all-MiniLM-L6-v2` | Natural language | ~80 MB |
| `jina-embeddings-v2-base-code` | Mixed code + natural language | ~160 MB |
| OpenAI `text-embedding-3-small` | High general quality | External API |

**Reason for choice:** `jina-embeddings-v2-base-code` was specifically trained for multilanguage source code and maintains good performance on natural language queries. The 160 MB size is acceptable for in-memory loading. Models via external API were discarded — code queries must not leave the machine.

---

## D-005 · External connectivity: Cloudflare Tunnel

**Decision:** Cloudflare Tunnel with a permanent subdomain (`mcp.yourdomain.com`) to expose the local server to web AI clients.

**Context:** Claude.ai and Gemini require publicly accessible HTTPS endpoints to connect to MCP servers. The server runs on the local machine without a fixed public IP.

**Alternatives considered:**

| Solution | Pros | Cons |
|---|---|---|
| Cloudflare Tunnel | Free, no port opening, own domain, Cloudflare Access available | Server must be on |
| ngrok | Quick setup | URL changes on every restart (free plan), cost on paid |
| VPS | Available 24/7 | Monthly cost, project data off the machine |
| Public IP + open port | Simple | Direct exposure, no automatic TLS, depends on ISP |

**Reason for choice:** Cloudflare Tunnel is the only free option with a permanent domain and without opening ports in the router. The extra Cloudflare Access layer allows edge authentication without implementing auth on the server.

**Known limitation:** The system only works remotely with the local computer on. Acceptable for current use.

---

## D-006 · Indexing strategy: function-scope chunking

**Decision:** Split files into chunks of ~50 lines respecting function scopes, with the content of the nearest `.ai-rules.md` embedded as metadata in each chunk.

**Context:** The size and chunking strategy directly affect the quality of semantic search and the volume of tokens returned to the LLM.

**Alternatives considered:** Chunking by fixed character count (ignores code structure), chunking by full file (chunks too large, high noise), chunking by function/scope (preserves semantic context).

**Reason for choice:** Chunks that respect function scopes preserve the semantic unit of the code. A chunk that starts in the middle of one function and ends in the middle of another is semantically incoherent for the LLM. The ~50-line limit balances granularity with sufficient context.

---

## D-007 · Scope rules: `.ai-rules.md` files

**Decision:** Each application subfolder (`/apps/*`) contains a `.ai-rules.md` with specific architectural rules, embedded as metadata in Qdrant chunks during indexing.

**Context:** Monorepo projects with multiple languages and frameworks require the LLM to respect different conventions by context. Injecting all rules globally wastes tokens and creates contradictions.

**Reason for choice:** By embedding the `.ai-rules.md` as metadata in Qdrant, the correct rules automatically accompany the correct code in the response — without additional logic in the server and without extra token cost for rules irrelevant to the query context.

---

## D-008 · Administrative panel: separate web interface

**Decision:** Own web interface with password authentication to configure projects, credentials and trigger reindexing. Settings written to local `config.json` with encrypted credentials.

**Context:** The MCP server needs dynamic configuration (adding projects, updating tokens) without requiring manual file editing or server restart.

**Alternatives considered:** Manual editing of `.env` / `config.json` (brittle, no validation), dedicated CLI (good terminal UX, bad on mobile), web interface (accessible from any device).

**Reason for choice:** The web interface allows managing the server remotely — including from a mobile phone — without opening a terminal. Encrypted credentials on disk avoid exposure as plaintext in the filesystem.

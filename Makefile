.PHONY: help setup dev server-dev stop \
        qdrant-up qdrant-down qdrant-logs \
        server admin index tunnel \
        frontend-setup frontend \
        prod-build prod-up prod-down prod-logs \
        check-venv proto

# =============================================================================
# Configuration
# =============================================================================
PID_DIR        := .pids
FRONTEND_DIR   := apps/frontend
COMPOSE_PROD   := docker compose -f docker-compose.prod.yml

# Colors for output
RESET  := \033[0m
BOLD   := \033[1m
GREEN  := \033[32m
YELLOW := \033[33m
CYAN   := \033[36m
RED    := \033[31m

# =============================================================================
# Help
# =============================================================================
help:
	@echo ""
	@echo "$(BOLD)Local MCP Server$(RESET)"
	@echo ""
	@echo "$(CYAN)Setup$(RESET)"
	@echo "  make setup            First run: installs dependencies and creates folders"
	@echo "  make frontend-setup   Creates the Next.js project in $(FRONTEND_DIR)/"
	@echo ""
	@echo "$(CYAN)Development$(RESET)"
	@echo "  make dev              Starts everything: Qdrant (Docker) + services directly on OS"
	@echo "  make stop             Stops all processes started by make dev"
	@echo ""
	@echo "$(CYAN)Individual services$(RESET)"
	@echo "  make qdrant-up        Starts Qdrant via Docker Compose"
	@echo "  make qdrant-down      Stops Qdrant"
	@echo "  make qdrant-logs      Qdrant logs in real time"
	@echo "  make server           Starts the MCP server (port 17800)"
	@echo "  make dev              Starts the MCP server with auto-reload (development)"
	@echo "  make server-dev       Starts everything in background: Qdrant + tunnel + all services"
	@echo "  make tunnel           Starts the Cloudflare Tunnel"
	@echo "  make admin            Starts the administrative panel (port 17801)"
	@echo "  make frontend         Starts the Next.js frontend (port 17801)"
	@echo "  make index            Runs the indexing worker"
	@echo ""
	@echo "$(CYAN)Local deploy (all services in containers)$(RESET)"
	@echo "  make prod-build       Build of all Docker images"
	@echo "  make prod-up          Starts all containers (builds first if needed)"
	@echo "  make prod-down        Stops all containers"
	@echo "  make prod-logs        Logs of all containers in real time"
	@echo ""

# =============================================================================
# Guard — uv environment must exist
# =============================================================================
check-venv:
	@if [ ! -f "uv.lock" ]; then \
		echo "$(RED)✗ uv.lock not found. Run make setup first.$(RESET)"; \
		exit 1; \
	fi

# =============================================================================
# Initial setup
# =============================================================================
setup:
	@echo "$(YELLOW)→ Installing Python dependencies...$(RESET)"
	uv sync
	@echo "$(YELLOW)→ Creating necessary folders...$(RESET)"
	mkdir -p $(PID_DIR) logs docs
	@echo "$(YELLOW)→ Organizing documentation in docs/...$(RESET)"
	@for file in ARCHITECTURE.md DECISIONS.md ENDPOINTS.md ROADMAP.md; do \
		if [ -f "$$file" ]; then \
			mv "$$file" docs/"$$file" && echo "$(GREEN)  ✓ $$file → docs/$$file$(RESET)"; \
		fi; \
	done
	@echo "$(YELLOW)→ Starting Qdrant...$(RESET)"
	$(MAKE) qdrant-up
	@echo "$(GREEN)✓ Setup complete.$(RESET)"
	@echo ""
	@echo "  Configure your $(BOLD)config.json$(RESET) and run $(BOLD)make dev$(RESET) to start."

# =============================================================================
# Qdrant (dev)
# =============================================================================
qdrant-up:
	@echo "$(YELLOW)→ Starting Qdrant...$(RESET)"
	docker compose up -d qdrant
	@echo "$(GREEN)✓ Qdrant available at http://localhost:17810$(RESET)"

qdrant-down:
	@echo "$(YELLOW)→ Stopping Qdrant...$(RESET)"
	docker compose stop qdrant

qdrant-logs:
	docker compose logs -f qdrant

# =============================================================================
# MCP Server
# =============================================================================
server: check-venv
	@if [ ! -f "server/main.py" ]; then \
		echo "$(RED)✗ server/main.py not found. Has Phase 2 been implemented?$(RESET)"; \
		exit 1; \
	fi
	@echo "$(YELLOW)→ Starting MCP server on port 17800...$(RESET)"
	uv run python server/main.py

dev: check-venv qdrant-up tunnel
	@if [ ! -f "server/main.py" ]; then \
		echo "$(RED)✗ server/main.py not found.$(RESET)"; \
		exit 1; \
	fi
	@echo "$(YELLOW)→ Starting MCP server with auto-reload on port 17800...$(RESET)"
	uv run uvicorn server.main:app --reload --reload-dir server --host 127.0.0.1 --port $${SERVER_PORT:-17800}

# =============================================================================
# Administrative panel
# =============================================================================
admin: check-venv
	@if [ ! -f "admin/app.py" ]; then \
		echo "$(RED)✗ admin/app.py not found. Has Phase 4 been implemented?$(RESET)"; \
		exit 1; \
	fi
	@echo "$(YELLOW)→ Starting admin panel on port 17801...$(RESET)"
	uv run python admin/app.py

# =============================================================================
# Indexer
# =============================================================================
index: check-venv
	@if [ ! -f "indexer/worker.py" ]; then \
		echo "$(RED)✗ indexer/worker.py not found. Has Phase 1 been implemented?$(RESET)"; \
		exit 1; \
	fi
	@echo "$(YELLOW)→ Running indexing worker...$(RESET)"
	uv run python indexer/worker.py

# =============================================================================
# Cloudflare Tunnel
# =============================================================================
tunnel:
	@if ! command -v cloudflared >/dev/null 2>&1; then \
		echo "$(RED)✗ cloudflared not installed$(RESET)"; exit 1; \
	fi
	@if [ ! -f "cloudflared/config.yml" ]; then \
		echo "$(RED)✗ cloudflared/config.yml not found$(RESET)"; exit 1; \
	fi
	@echo "$(YELLOW)→ Starting Cloudflare Tunnel...$(RESET)"
	cloudflared tunnel --config cloudflared/config.yml run >> logs/tunnel.log 2>&1 & \
	PID=$$!; echo $$PID > $(PID_DIR)/tunnel.pid; sleep 2; \
	if kill -0 $$PID 2>/dev/null; then \
		echo "$(GREEN)✓ Tunnel           → mcp.vectorleads.com.br$(RESET)"; \
	else \
		echo "$(RED)✗ Tunnel failed to start. Check logs/tunnel.log$(RESET)"; \
	fi

# =============================================================================
# Frontend (Next.js)
# =============================================================================
frontend-setup:
	@if [ -d "$(FRONTEND_DIR)" ]; then \
		echo "$(YELLOW)⚠ $(FRONTEND_DIR)/ already exists. Aborting to avoid overwriting.$(RESET)"; \
		exit 1; \
	fi
	@echo "$(YELLOW)→ Creating Next.js project in $(FRONTEND_DIR)/...$(RESET)"
	mkdir -p apps
	npx create-next-app@latest $(FRONTEND_DIR) \
		--typescript \
		--tailwind \
		--eslint \
		--app \
		--no-git
	@echo "$(YELLOW)→ Removing internal .git/ if it was created...$(RESET)"
	rm -rf $(FRONTEND_DIR)/.git
	@echo "$(GREEN)✓ Frontend created in $(FRONTEND_DIR)/ without internal git repository.$(RESET)"
	@echo "  Run $(BOLD)make frontend$(RESET) to start the development server."

frontend:
	@echo "$(YELLOW)→ Starting Next.js frontend on port $${ADMIN_PORT:-17801}...$(RESET)"
	cd $(FRONTEND_DIR) && npm run dev -- -p $${ADMIN_PORT:-17801}

# =============================================================================
# Server-dev — starts everything (Qdrant in Docker, other services on OS)
# =============================================================================
server-dev: check-venv qdrant-up tunnel
	@echo "$(YELLOW)→ Starting all services...$(RESET)"
	mkdir -p $(PID_DIR)

	@# MCP Server
	@if [ ! -f "server/main.py" ]; then \
		echo "$(YELLOW)⚠ server/main.py not found — skipping MCP server.$(RESET)"; \
	else \
		uv run python server/main.py >> logs/server.log 2>&1 & \
		PID=$$!; \
		echo $$PID > $(PID_DIR)/server.pid; \
		sleep 1; \
		if kill -0 $$PID 2>/dev/null; then \
			echo "$(GREEN)✓ MCP Server       → http://localhost:17800$(RESET)"; \
		else \
			echo "$(RED)✗ MCP Server failed to start. Check logs/server.log$(RESET)"; \
		fi; \
	fi

	@# Admin panel
	@if [ ! -f "admin/app.py" ]; then \
		echo "$(YELLOW)⚠ admin/app.py not found — skipping admin panel.$(RESET)"; \
	else \
		uv run python admin/app.py >> logs/admin.log 2>&1 & \
		PID=$$!; \
		echo $$PID > $(PID_DIR)/admin.pid; \
		sleep 1; \
		if kill -0 $$PID 2>/dev/null; then \
			echo "$(GREEN)✓ Admin panel      → http://localhost:17801$(RESET)"; \
		else \
			echo "$(RED)✗ Admin panel failed to start. Check logs/admin.log$(RESET)"; \
		fi; \
	fi

	@# Frontend
	@if [ -d "$(FRONTEND_DIR)" ]; then \
		cd $(FRONTEND_DIR) && npm run dev -- -p $${ADMIN_PORT:-17801} >> ../logs/frontend.log 2>&1 & \
		PID=$$!; \
		echo $$PID > ../$(PID_DIR)/frontend.pid; \
		sleep 1; \
		if kill -0 $$PID 2>/dev/null; then \
			echo "$(GREEN)✓ Frontend         → http://localhost:17801$(RESET)"; \
		else \
			echo "$(RED)✗ Frontend failed to start. Check logs/frontend.log$(RESET)"; \
		fi; \
	else \
		echo "$(YELLOW)⚠ Frontend not found. Run make frontend-setup first.$(RESET)"; \
	fi

	@echo ""
	@echo "$(BOLD)All services are running in the background.$(RESET)"
	@echo "Logs available in $(BOLD)logs/$(RESET)"
	@echo "To stop everything: $(BOLD)make stop$(RESET)"

# =============================================================================
# Stop — stops all dev services
# =============================================================================
stop:
	@echo "$(YELLOW)→ Stopping services...$(RESET)"

	@for service in server admin frontend tunnel; do \
		PID_FILE=$(PID_DIR)/$$service.pid; \
		if [ -f "$$PID_FILE" ]; then \
			PID=$$(cat $$PID_FILE); \
			if kill -0 $$PID 2>/dev/null; then \
				pkill -P $$PID 2>/dev/null; \
				kill $$PID && echo "$(GREEN)✓ $$service stopped (PID $$PID)$(RESET)"; \
			else \
				echo "$(YELLOW)⚠ $$service was not running$(RESET)"; \
			fi; \
			rm -f $$PID_FILE; \
		fi; \
	done

	@$(MAKE) qdrant-down
	@echo "$(GREEN)✓ Everything stopped.$(RESET)"

# =============================================================================
# Local deploy — all services in containers
# =============================================================================
prod-build:
	@echo "$(YELLOW)→ Building Docker images...$(RESET)"
	$(COMPOSE_PROD) build
	@echo "$(GREEN)✓ Build complete.$(RESET)"

prod-up:
	@if [ -z "$$($(COMPOSE_PROD) images -q 2>/dev/null)" ]; then \
		echo "$(YELLOW)⚠ Images not built yet. Running prod-build first...$(RESET)"; \
		$(MAKE) prod-build; \
	fi
	@echo "$(YELLOW)→ Starting all containers...$(RESET)"
	$(COMPOSE_PROD) up -d
	@echo "$(GREEN)✓ Services available:$(RESET)"
	@echo "   MCP Server    → http://localhost:17800"
	@echo "   Admin panel   → http://localhost:17801"
	@echo "   Frontend      → http://localhost:3000"
	@echo "   Qdrant        → http://localhost:17810"

prod-down:
	@echo "$(YELLOW)→ Stopping all containers...$(RESET)"
	$(COMPOSE_PROD) down
	@echo "$(GREEN)✓ Everything stopped.$(RESET)"

prod-logs:
	$(COMPOSE_PROD) logs -f

# =============================================================================
# Local deploy — all services in containers
# =============================================================================

proto:
	@echo "Generating Python stubs..."
	uv run python -m grpc_tools.protoc -I./proto --python_out=./server/pb --grpc_python_out=./server/pb ./proto/mcp_context.proto
	@echo "Fixing relative imports in Python..."
	sed -i 's/^import mcp_context_pb2 as mcp__context__pb2/from . import mcp_context_pb2 as mcp__context__pb2/' ./server/pb/mcp_context_pb2_grpc.py
	
	@echo "Generating Go stubs..."
	mkdir -p ./parser/pb
	protoc -I./proto --go_out=./parser/pb --go_opt=paths=source_relative \
	    --go-grpc_out=./parser/pb --go-grpc_opt=paths=source_relative \
	    ./proto/mcp_context.proto
	@echo "Success! Stubs generated."

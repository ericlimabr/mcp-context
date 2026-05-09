import os
from fastmcp import FastMCP
from dotenv import load_dotenv
from starlette.middleware import Middleware
from starlette.middleware.cors import CORSMiddleware

load_dotenv()

TRANSPORT_METHOD = "sse"

mcp = FastMCP(name="Context Provider")

@mcp.tool()
async def get_my_notes() -> str:
    """Get all notes for a user"""
    return "Not notes so far"

@mcp.tool()
def add_note(content: str) -> str:
    """Add a note for a user"""
    return f""

app = mcp.http_app(transport=TRANSPORT_METHOD)

CORS_ORIGINS = os.getenv("CORS_ORIGINS", "http://localhost:17801").split(",")

if __name__ == "__main__":
    mcp.run(
        transport=TRANSPORT_METHOD,
        host="127.0.0.1",
        port=int(os.getenv("SERVER_PORT", 17800)),
        middleware=[
            Middleware(
                CORSMiddleware,
                allow_origins=CORS_ORIGINS,
                allow_credentials=True,
                allow_methods=["*"],
                allow_headers=["*"],
            ),
        ]
    )

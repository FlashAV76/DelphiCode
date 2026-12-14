@echo off
REM Delphi Code MCP Proxy - stdio to HTTP bridge
REM Uses Node.js to handle stdin/stdout JSON-RPC

node "%~dp0delphi-mcp-proxy.js"

#!/usr/bin/env pwsh
# Delphi Code MCP Proxy - stdio to HTTP bridge
# Reads JSON-RPC from stdin, POSTs to localhost:53000/mcp, writes response to stdout
$port = 53000
$serverUrl = "http://localhost:$port/mcp"

# Read the MCP access token written by the Delphi wizard to
# %LOCALAPPDATA%\CnWizards\mcp-token.txt. The server requires it so that
# arbitrary local processes / web pages cannot drive the IDE.
$mcpToken = ""
try {
    $tokenFile = Join-Path $env:LOCALAPPDATA "CnWizards\mcp-token.txt"
    if (Test-Path $tokenFile) {
        $mcpToken = (Get-Content $tokenFile -Raw).Trim()
    }
} catch {
    $mcpToken = ""
}

[Console]::InputEncoding = [Text.Encoding]::UTF8
[Console]::OutputEncoding = [Text.Encoding]::UTF8

while ($line = [Console]::In.ReadLine()) {
    if ([string]::IsNullOrWhiteSpace($line)) { continue }

    try {
        $headers = @{ "Content-Type" = "application/json" }
        if ($mcpToken) { $headers["X-MCP-Token"] = $mcpToken }
        $response = Invoke-RestMethod -Uri $serverUrl -Method Post -Body $line -Headers $headers -ErrorAction Stop
        $responseJson = $response | ConvertTo-Json -Compress -Depth 10
        [Console]::Out.WriteLine($responseJson)
    }
    catch {
        $errorObj = @{
            jsonrpc = "2.0"
            id = $null
            error = @{
                code = -32000
                message = "Proxy error: $($_.Exception.Message)"
            }
        }
        [Console]::Out.WriteLine(($errorObj | ConvertTo-Json -Compress))
    }
}

#!/usr/bin/env node
const http = require('http');
const readline = require('readline');
const fs = require('fs');
const path = require('path');

const PORT = 53000;
const HOST = '127.0.0.1';

// 读取 MCP 访问令牌。令牌由 Delphi 向导在启动时写入
// %LOCALAPPDATA%\DelphiCode\mcp-token.txt，服务器要求每个请求携带该令牌，
// 防止任意本地进程/网页驱动 IDE。读取失败时退化为不携带令牌。
let MCP_TOKEN = '';
try {
  const realFile = path.join(process.env.LOCALAPPDATA || '', 'DelphiCode', 'mcp-token.txt');
  if (fs.existsSync(realFile)) {
    MCP_TOKEN = fs.readFileSync(realFile, 'utf-8').trim();
  }
} catch (e) {
  MCP_TOKEN = '';
}

const rl = readline.createInterface({
  input: process.stdin,
  output: process.stdout,
  terminal: false
});

rl.on('line', (line) => {
  if (!line.trim()) return;

  const body = Buffer.from(line, 'utf-8');
  const headers = {
    'Content-Type': 'application/json',
    'Content-Length': body.length
  };
  if (MCP_TOKEN) {
    headers['X-MCP-Token'] = MCP_TOKEN;
  }
  const options = {
    hostname: HOST,
    port: PORT,
    path: '/mcp',
    method: 'POST',
    headers: headers
  };

  const req = http.request(options, (res) => {
    let data = '';
    res.on('data', (chunk) => { data += chunk; });
    res.on('end', () => {
      process.stdout.write(data + '\n');
    });
  });

  req.on('error', (err) => {
    const errorResp = JSON.stringify({
      jsonrpc: '2.0',
      id: null,
      error: { code: -32000, message: 'Proxy error: ' + err.message }
    });
    process.stdout.write(errorResp + '\n');
  });

  req.write(body);
  req.end();
});

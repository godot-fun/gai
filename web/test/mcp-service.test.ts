import assert from "node:assert/strict";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

test("McpService accepts an empty server configuration", async () => {
  const directory = await mkdtemp(join(tmpdir(), "gai-mcp-"));
  const configPath = join(directory, "mcp.json");
  const previousPath = process.env.MCP_CONFIG_PATH;
  try {
    await writeFile(configPath, JSON.stringify({ servers: {} }));
    // config snapshots the environment on import, so the path must be set before loading the service.
    process.env.MCP_CONFIG_PATH = configPath;
    const { McpService } = await import("../src/services/mcp-service");
    const service = new McpService();
    assert.deepEqual(await service.listTools(), []);
    await service.close();
  } finally {
    if (previousPath === undefined) delete process.env.MCP_CONFIG_PATH;
    else process.env.MCP_CONFIG_PATH = previousPath;
    await rm(directory, { recursive: true, force: true });
  }
});

test("a failed tool listing closes the connected client and allows a retry", async (t) => {
  const { config } = await import("../src/config");
  const { Client } = await import("@modelcontextprotocol/client");
  const { McpService } = await import("../src/services/mcp-service");
  const directory = await mkdtemp(join(tmpdir(), "gai-mcp-retry-"));
  const original = config.mcpConfigPath;
  const service = new McpService();
  t.after(async () => {
    config.mcpConfigPath = original;
    await service.close();
    await rm(directory, { recursive: true, force: true });
  });

  config.mcpConfigPath = join(directory, "mcp.json");
  const local = { transport: "http", url: "http://127.0.0.1/" };
  await writeFile(config.mcpConfigPath, JSON.stringify({ servers: { local } }));
  const connect = t.mock.method(Client.prototype, "connect", async () => {});
  const close = t.mock.method(Client.prototype, "close", async () => {});
  const list = t.mock.method(Client.prototype, "listTools", async () => ({ tools: [] }));
  list.mock.mockImplementationOnce(async () => { throw new Error("unavailable"); });

  await assert.rejects(service.listTools(), /unavailable/);
  assert.equal(close.mock.callCount(), 1);
  assert.deepEqual(await service.listTools(), []);
  assert.equal(connect.mock.callCount(), 2);
});

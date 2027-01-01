import assert from "node:assert/strict";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test, type TestContext } from "node:test";
import { Client } from "@modelcontextprotocol/client";
import { McpService } from "../src/mcp";

async function createService(t: TestContext, servers: object) {
  const directory = await mkdtemp(join(tmpdir(), "gai-mcp-"));
  const file = join(directory, "mcp.json");
  const service = new McpService(file);
  t.after(async () => {
    await service.close();
    await rm(directory, { recursive: true, force: true });
  });
  await writeFile(file, JSON.stringify({ servers }));
  return service;
}

const local = { transport: "http", url: "http://127.0.0.1/" };

test("McpService accepts an empty server configuration", async (t) => {
  const service = await createService(t, {});
  assert.deepEqual(await service.listTools(), []);
});

test("a failed tool listing closes the connected client and allows a retry", async (t) => {
  const service = await createService(t, { local });
  const connect = t.mock.method(Client.prototype, "connect", async () => {});
  const close = t.mock.method(Client.prototype, "close", async () => {});
  const list = t.mock.method(Client.prototype, "listTools", async () => ({ tools: [] }));
  list.mock.mockImplementationOnce(async () => { throw new Error("unavailable"); });

  await assert.rejects(service.listTools(), /unavailable/);
  assert.equal(close.mock.callCount(), 1);
  assert.deepEqual(await service.listTools(), []);
  assert.equal(connect.mock.callCount(), 2);
});

test("concurrent requests share one tool list until the service is closed", async (t) => {
  const service = await createService(t, { local });
  const tool = { name: "get.item", inputSchema: { type: "object" } };
  t.mock.method(Client.prototype, "connect", async () => {});
  t.mock.method(Client.prototype, "close", async () => {});
  const list = t.mock.method(Client.prototype, "listTools", async () => ({ tools: [tool] }));
  t.mock.method(Client.prototype, "callTool", async () => ({ content: [] }));

  const [tools] = await Promise.all([service.listTools(), service.callTool("local", tool.name, {})]);
  assert.equal(tools[0].qualifiedName, "mcp__local__get_item");
  assert.deepEqual(await service.listTools(), tools);
  assert.equal(list.mock.callCount(), 1);
  await service.close();
  await service.listTools();
  assert.equal(list.mock.callCount(), 2);
});

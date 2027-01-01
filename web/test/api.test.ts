import assert from "node:assert/strict";
import { once } from "node:events";
import { test, type TestContext } from "node:test";
import axios from "axios";
import { createApiServer } from "../src/api/index";
import { mcpService } from "../src/services/mcp-service";

async function startApi(t: TestContext) {
  const server = createApiServer();
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => { if (server.listening) server.close(); });
  const address = server.address();
  assert.ok(address && typeof address === "object");
  const client = axios.create({
    baseURL: `http://127.0.0.1:${address.port}`,
    proxy: false,
    validateStatus: () => true,
  });
  return { client, server };
}

test("routing matches method and path before reading the request body", async (t) => {
  const { client } = await startApi(t);
  const health = await client.get("/healthy?check=1");
  assert.equal(health.status, 200);
  assert.equal(health.data.status, "ok");
  assert.equal(health.headers["cache-control"], "no-store");

  for (const path of ["/healthy", "/unknown"]) {
    const response = await client.post(path, "{");
    assert.equal(response.status, 404);
    assert.equal(response.data.error.code, "NOT_FOUND");
  }
});

test("JSON endpoints distinguish empty, malformed and non-object bodies", async (t) => {
  const { client } = await startApi(t);
  const empty = await client.post("/browser/close");
  assert.equal(empty.status, 400);
  assert.equal(empty.data.error.code, "INVALID_REQUEST");
  const malformed = await client.post("/browser/close", "{");
  assert.equal(malformed.status, 400);
  assert.equal(malformed.data.error.code, "INVALID_JSON");
  const array = await client.post("/browser/close", []);
  assert.equal(array.status, 400);
  assert.equal(array.data.error.code, "INVALID_REQUEST");
  const closed = await client.post("/browser/close", { sessionId: 1 });
  assert.deepEqual(closed.data, { status: "closed", sessionId: 1 });
});

test("animation play and close take no body, open requires a valid duration when supplied", async (t) => {
  const { client } = await startApi(t);
  const invalid = await client.post("/animation/open", { htmlPath: "a.html", duration: 0 });
  assert.equal(invalid.status, 400);
  const play = await client.post("/animation/play");
  assert.equal(play.status, 409);
  assert.equal(play.data.error.code, "ANIMATION_NOT_OPEN");
  const close = await client.post("/animation/close");
  assert.deepEqual(close.data, { status: "closed" });
});

test("MCP defaults missing arguments to an object and reports upstream failures", async (t) => {
  const { client } = await startApi(t);
  t.mock.method(mcpService, "listTools", async () => []);
  const call = t.mock.method(mcpService, "callTool", async () => { throw new Error("offline"); });
  assert.deepEqual((await client.get("/mcp/tools")).data, { tools: [] });
  const response = await client.post("/mcp/call", { server: "local", name: "read" });
  assert.deepEqual(call.mock.calls[0].arguments, ["local", "read", {}]);
  assert.equal(response.status, 502);
  assert.deepEqual(response.data.error, { code: "MCP_CALL_FAILED", message: "offline" });
});

test("stop sends its response before closing the server", { timeout: 5000 }, async (t) => {
  const { client, server } = await startApi(t);
  const closed = once(server, "close");
  const response = await client.post("/stop");
  assert.deepEqual(response.data, { status: "stopping" });
  await closed;
});

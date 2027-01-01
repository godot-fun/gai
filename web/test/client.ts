import assert from "node:assert/strict";
import { once } from "node:events";
import type { Server } from "node:http";
import type { TestContext } from "node:test";
import axios from "axios";
import { config } from "../src/config";

/** Bypass the browser proxy when testing the running server. */
export const client = axios.create({
  baseURL: `http://${config.host}:${config.port}`,
  proxy: false,
});

export async function expectBadRequest(path: string, body: object): Promise<{ code: string; message: string }> {
  const response = await client.post(path, body, { validateStatus: () => true });
  assert.equal(response.status, 400);
  assert.ok(response.data.error);
  return response.data.error;
}

/** Give each local test server its own port and close it after the test. */
export async function listen(t: TestContext, server: Server): Promise<string> {
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => { if (server.listening) server.close(); });
  const address = server.address();
  assert.ok(address && typeof address === "object");
  return `http://127.0.0.1:${address.port}`;
}

/** Local API tests do not launch a browser. */
export async function startApi(t: TestContext) {
  const { createApiServer } = await import("../src/api");
  const server = createApiServer();
  const baseURL = await listen(t, server);
  const client = axios.create({
    baseURL,
    proxy: false,
    validateStatus: () => true,
  });
  return { client, server };
}

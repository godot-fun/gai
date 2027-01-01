import assert from "node:assert/strict";
import { once } from "node:events";
import type { TestContext } from "node:test";
import axios from "axios";
import { config } from "../src/config";

/** Base URL of the local server; the API tests expect it to be running already (see README). */
export const baseUrl = `http://${config.host}:${config.port}`;

/** The environment may export HTTP_PROXY for the browser; the local server must be reached directly. */
export const client = axios.create({ proxy: false });

/** Local API tests use an isolated port and do not launch a browser. */
export async function startApi(t: TestContext) {
  const { createApiServer } = await import("../src/api");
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

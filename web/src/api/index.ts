import { createServer, type Server, type ServerResponse } from "node:http";
import { REQUEST_TIMEOUT_MS } from "../config";
import { HttpError, HttpStatus, readJsonBody, sendError, sendJson, type JsonObject } from "../http";
import { closeAnimation, openAnimation, playAnimation } from "./animation";
import { closeBrowserSession, executeBrowserActions } from "./browser";
import { fetchPage } from "./fetch";
import { callTool, listTools } from "./mcp";
import { search } from "./search";
import { health, stopServer } from "./system";
import { downloadVideo, videoStatus } from "./video";

interface Route {
  requiresBody?: boolean;
  status?: number;
  handle(body: JsonObject, response: ServerResponse, server: Server): unknown;
}

const routes: Record<string, Route> = {
  "GET /healthy": { handle: health },
  "POST /stop": { handle: stopServer },
  "POST /fetch": { requiresBody: true, handle: fetchPage },
  "POST /search": { requiresBody: true, handle: search },
  "POST /browser/execute": { requiresBody: true, handle: executeBrowserActions },
  "POST /browser/close": { requiresBody: true, handle: closeBrowserSession },
  "POST /animation/open": { requiresBody: true, handle: openAnimation },
  "POST /animation/play": { handle: playAnimation },
  "POST /animation/close": { handle: closeAnimation },
  "GET /mcp/tools": { handle: listTools },
  "POST /mcp/call": { requiresBody: true, handle: callTool },
  "POST /video/download": { requiresBody: true, handle: downloadVideo, status: HttpStatus.ACCEPTED },
  "POST /video/download/status": { requiresBody: true, handle: videoStatus },
};

export const endpoints = Object.keys(routes);

export function createApiServer(): Server {
  const server = createServer(async (request, response) => {
    response.setTimeout(REQUEST_TIMEOUT_MS, () => {
      if (response.headersSent) response.destroy();
      else sendError(response, new HttpError(HttpStatus.GATEWAY_TIMEOUT, "REQUEST_TIMEOUT", "Request timed out"));
    });

    try {
      // Use a fixed base so routing never depends on a client-supplied Host header.
      const path = new URL(request.url ?? "/", "http://localhost").pathname;
      const route = routes[`${request.method} ${path}`];
      if (!route) throw new HttpError(HttpStatus.NOT_FOUND, "NOT_FOUND", "Route not found");

      const body = route.requiresBody ? await readJsonBody(request) : {};
      if (response.destroyed || response.headersSent) return;
      const result = await route.handle(body, response, server);
      if (!response.destroyed && !response.headersSent) sendJson(response, route.status ?? HttpStatus.OK, result);
    } catch (error) {
      if (!response.headersSent) sendError(response, error);
      else response.destroy(error instanceof Error ? error : undefined);
    }
  });
  return server;
}

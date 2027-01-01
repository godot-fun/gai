import { createServer, type Server, type ServerResponse } from "node:http";
import { config, REQUEST_TIMEOUT_MS } from "./config";
import {
  HttpError, HttpStatus, optionalString, readJsonBody, requireInteger, requireObject, requireString,
  sendError, sendJson, type JsonObject,
} from "./http";
import { readActions } from "./services/browser/browser-actions";
import { browserService, navigatePage, pageFailure } from "./services/browser/browser-service";
import { browserSessionManager } from "./services/browser/browser-session";
import { captureScreenshot, readScreenshotOptions } from "./services/browser/screenshot-service";
import { searchWeb } from "./services/browser/search";
import { mcpService } from "./services/mcp-service";
import { videoService } from "./services/video/video-service";
import { errorMessage, parseHttpUrl, raceTimeout } from "./utils";

const startedAt = Date.now();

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

function health() {
  return {
    status: "ok",
    browser: browserService.isReady() ? "ready" : "disconnected",
    uptimeSeconds: Math.floor((Date.now() - startedAt) / 1000),
    pid: process.pid,
    internalWindowControl: browserService.internalWindowControl,
  };
}

async function stopServer(_body: JsonObject, response: ServerResponse, server: Server) {
  // The caller may kill the process after the reply. Give child processes up to 5s to exit first.
  response.shouldKeepAlive = false;
  await raceTimeout(shutdown(server, "/stop"), 5_000);
  return { status: "stopping" };
}

/** Stop accepting connections and let Node finish sending any outstanding responses. */
export async function shutdown(server: Server, reason: string): Promise<void> {
  if (!server.listening) return;
  console.log(`Received ${reason}; shutting down...`);
  server.close();
  try {
    await Promise.all([
      videoService.close(),
      browserSessionManager.closeAll(),
      browserService.close(),
      mcpService.close(),
    ]);
  } catch (error) {
    console.error("Shutdown failed", error);
    process.exitCode = 1;
  }
}

async function fetchPage(body: JsonObject) {
  const url = requireString(body.url, "url");
  const options = readScreenshotOptions(body.screenshotPath);
  const requestedUrl = parseHttpUrl(url);
  if (requestedUrl === null) throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_URL", "url must be a valid absolute http or https URL");
  const page = await browserService.openPage();
  try {
    await navigatePage(page, requestedUrl.href);
    const content = await browserService.extractPageMarkdown(page);
    const screenshot = await captureScreenshot(page, options);
    return {
      url: requestedUrl.href,
      finalUrl: page.url(),
      ...content,
      contentType: "markdown",
      ...screenshot,
    };
  } catch (error) {
    throw pageFailure(error, "Page navigation", "FETCH_FAILED");
  } finally {
    await browserService.releasePage(page);
  }
}

function search(body: JsonObject) {
  const query = requireString(body.query, "query").trim();
  const count = body.count;
  if (typeof count !== "number") throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "count must be a number");

  let engine = body.engine;
  if (engine === undefined) engine = config.proxy ? "google" : "bing";
  if (engine !== "google" && engine !== "bing") {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "engine must be bing or google");
  }
  return searchWeb(query, count, engine, readScreenshotOptions(body.screenshotPath));
}

/** Validate the whole batch before creating a session or touching the page. */
async function executeBrowserActions(body: JsonObject, response: ServerResponse) {
  const sessionId = requireInteger(body.sessionId, "sessionId");
  const actions = readActions(body.actions);
  const needsScreenshot = actions.at(-1)?.action === "screenshot";
  const options = readScreenshotOptions(body.screenshotPath, needsScreenshot);

  const session = actions[0].action === "open"
    ? browserSessionManager.getOrCreate(sessionId)
    : browserSessionManager.get(sessionId);
  const controller = new AbortController();
  const cancel = () => controller.abort();
  response.once("close", cancel);
  response.once("timeout", cancel);
  try {
    return await session.execute(actions, options, controller.signal);
  } finally {
    response.off("close", cancel);
    response.off("timeout", cancel);
  }
}

async function closeBrowserSession(body: JsonObject) {
  const sessionId = requireInteger(body.sessionId, "sessionId");
  await browserSessionManager.close(sessionId);
  return { status: "closed", sessionId };
}

async function listTools() {
  return { tools: await mcpService.listTools() };
}

async function callTool(body: JsonObject) {
  const server = requireString(body.server, "server");
  const name = requireString(body.name, "name");
  const args = body.arguments === undefined ? {} : requireObject(body.arguments);
  try {
    return await mcpService.callTool(server, name, args);
  } catch (error) {
    throw new HttpError(HttpStatus.BAD_GATEWAY, "MCP_CALL_FAILED", errorMessage(error));
  }
}

function downloadVideo(body: JsonObject) {
  const url = requireString(body.url, "url");
  const outputDir = optionalString(body.outputDir, "outputDir");
  return videoService.submit(url, outputDir);
}

function videoStatus(body: JsonObject) {
  return videoService.status(requireString(body.taskId, "taskId"));
}

import type { IncomingMessage, ServerResponse } from "node:http";
import { HttpStatus, sendJson } from "../http";
import { browserService } from "../services/browser/browser-service";
import { registerApi, type ApiRoute } from "./route";

export class HealthyApi implements ApiRoute {
  readonly method = "GET";
  readonly path = "/healthy";
  private readonly startedAt = Date.now();

  handle(_request: IncomingMessage, response: ServerResponse): void {
    // Answering this request proves the server is up. The browser relaunches itself after an
    // unexpected close, so its readiness is reported beside the status instead of failing the server.
    const ready = browserService.isReady();
    sendJson(response, HttpStatus.OK, {
      status: "ok",
      browser: ready ? "ready" : "disconnected",
      uptimeSeconds: Math.floor((Date.now() - this.startedAt) / 1000),
      pid: process.pid,
      internalWindowControl: browserService.internalWindowControl,
    });
  }
}

registerApi(new HealthyApi());

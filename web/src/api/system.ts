import type { Server, ServerResponse } from "node:http";
import type { JsonObject } from "../http";
import { browserService } from "../services/browser/browser-service";
import { closeChildren, shutdown } from "../shutdown";
import { raceTimeout } from "../utils";

const startedAt = Date.now();

export function health() {
  return {
    status: "ok",
    browser: browserService.isReady() ? "ready" : "disconnected",
    uptimeSeconds: Math.floor((Date.now() - startedAt) / 1000),
    pid: process.pid,
    internalWindowControl: browserService.internalWindowControl,
  };
}

export async function stopServer(_body: JsonObject, response: ServerResponse, server: Server) {
  // The caller may kill the process after the reply. Give child processes up to 5s to exit first.
  try {
    await raceTimeout(closeChildren(), 5_000);
  } catch (error) {
    console.error("Pre-shutdown cleanup failed", error);
  }
  response.once("finish", () => setTimeout(() => shutdown(server, "/stop"), 100));
  return { status: "stopping" };
}

import type { IncomingMessage, ServerResponse } from "node:http";
import { HttpError, HttpStatus, optionalString, readJsonBody, requireInteger, requireObject, requireString, sendOk } from "../http";
import { BROWSER_OBSERVE_MODES, type BrowserObserveMode } from "../services/browser/browser-types";
import { browserSessionManager } from "../services/browser/browser-session-manager";
import { validateScreenshotPath } from "../services/browser/screenshot-service";
import { isOneOf } from "../utils";
import { readSteps } from "./browser-steps";
import { registerApi, type ApiRoute } from "./route";

/** Runs steps on the session's page. Step failures return `200` with `ok: false`; malformed requests return 4xx. */
export class BrowserActionApi implements ApiRoute {
  readonly method = "POST";
  readonly path = "/browser/action";

  async handle(request: IncomingMessage, response: ServerResponse): Promise<void> {
    const body = requireObject(await readJsonBody(request));
    const screenshotPath = requireString(body.screenshotPath, "screenshotPath");
    validateScreenshotPath(screenshotPath);
    const steps = readSteps(body.steps);
    sendOk(response, await browserSessionManager.get(requireInteger(body.sessionId, "sessionId")).act(steps, screenshotPath));
  }
}

export class BrowserOpenApi implements ApiRoute {
  readonly method = "POST";
  readonly path = "/browser/open";

  async handle(request: IncomingMessage, response: ServerResponse): Promise<void> {
    const body = requireObject(await readJsonBody(request));
    const sessionId = requireInteger(body.sessionId, "sessionId");
    const url = requireString(body.url, "url");
    sendOk(response, await browserSessionManager.getOrCreate(sessionId).open(url));
  }
}

export class BrowserObserveApi implements ApiRoute {
  readonly method = "POST";
  readonly path = "/browser/observe";

  async handle(request: IncomingMessage, response: ServerResponse): Promise<void> {
    const body = requireObject(await readJsonBody(request));
    const mode = readObserveMode(body.mode);
    // Only the screenshot view needs a path; the other views accept an optional one for their preview.
    const screenshotPath = mode === "screenshot" ? requireString(body.screenshotPath, "screenshotPath") : optionalString(body.screenshotPath, "screenshotPath");
    validateScreenshotPath(screenshotPath);
    sendOk(response, await browserSessionManager.get(requireInteger(body.sessionId, "sessionId")).observe(mode, screenshotPath));
  }
}

export class BrowserCloseApi implements ApiRoute {
  readonly method = "POST";
  readonly path = "/browser/close";

  async handle(request: IncomingMessage, response: ServerResponse): Promise<void> {
    const body = requireObject(await readJsonBody(request));
    const sessionId = requireInteger(body.sessionId, "sessionId");
    await browserSessionManager.close(sessionId);
    sendOk(response, { status: "closed", sessionId });
  }
}

function readObserveMode(value: unknown): BrowserObserveMode {
  if (!isOneOf(value, BROWSER_OBSERVE_MODES)) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `mode must be one of: ${BROWSER_OBSERVE_MODES.join(", ")}`);
  }
  return value;
}

registerApi(new BrowserActionApi());
registerApi(new BrowserOpenApi());
registerApi(new BrowserObserveApi());
registerApi(new BrowserCloseApi());

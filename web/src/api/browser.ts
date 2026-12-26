import path from "node:path";
import type { IncomingMessage, ServerResponse } from "node:http";
import { HttpError, HttpStatus, optionalString, readJsonBody, requireInteger, requireObject, requireString, sendOk } from "../http";
import { BROWSER_OBSERVE_MODES, BROWSER_STEP_ACTIONS, type BrowserObserveMode, type BrowserStep, type BrowserStepAction } from "../services/browser/browser-types";
import { browserSessionManager } from "../services/browser/browser-session-manager";
import { validateScreenshotPath } from "../services/browser/screenshot-service";
import { isBlank, isOneOf } from "../utils";
import { registerApi, type ApiRoute } from "./route";

/** String fields copied from an incoming step. */
type StepField = "ref" | "selector" | "toRef" | "toSelector" | "text" | "key" | "value";

/** Fields accepted by each action; unrelated fields are dropped. */
const FIELDS: Readonly<Record<BrowserStepAction, readonly StepField[]>> = {
  click: ["ref", "selector"],
  type: ["ref", "selector", "text"],
  press: ["ref", "selector", "key"],
  hover: ["ref", "selector"],
  hold: ["ref", "selector"],
  drag: ["ref", "selector", "toRef", "toSelector"],
  select: ["ref", "selector", "value"],
  upload: ["ref", "selector"],
  scroll: ["ref", "selector"],
  dialog: ["value", "text"],
  back: [],
  forward: [],
  reload: [],
};

/** The one field an action cannot run without. */
const REQUIRED: Readonly<Partial<Record<BrowserStepAction, StepField>>> = {
  type: "text",
  press: "key",
  select: "value",
};

/** Actions that require a ref or selector. */
const NEEDS_TARGET: readonly BrowserStepAction[] = ["click", "type", "hover", "hold", "drag", "select", "upload"];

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

function readSteps(value: unknown): BrowserStep[] {
  if (!Array.isArray(value) || value.length === 0) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "steps must be a non-empty array");
  }
  return value.map((entry, index) => readStep(entry, index));
}

function readStep(value: unknown, index: number): BrowserStep {
  const step = requireObject(value);
  const action = step.action;
  if (!isOneOf(action, BROWSER_STEP_ACTIONS)) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_ACTION", `steps[${index}].action must be one of: ${BROWSER_STEP_ACTIONS.join(", ")}`);
  }
  const parsed: BrowserStep = { action };
  for (const field of FIELDS[action]) {
    const raw = optionalString(step[field], `steps[${index}].${field}`);
    if (raw !== undefined) parsed[field] = raw;
  }
  if (action === "upload") {
    const files = step.files;
    if (!Array.isArray(files) || !files.length || !files.every((file) => typeof file === "string" && path.isAbsolute(file) && !file.includes("\0"))) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}].files must be a non-empty array of absolute local paths`);
    }
    parsed.files = files;
  }
  if (action === "scroll") {
    const direction = optionalString(step.direction, `steps[${index}].direction`);
    if (direction === "up" || direction === "down") parsed.direction = direction;
    else if (direction !== undefined) throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}].direction must be up or down`);
  }
  if (action === "dialog" && parsed.value !== "accept" && parsed.value !== "dismiss") {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}].value must be accept or dismiss`);
  }

  const required = REQUIRED[action];
  if (required !== undefined && isBlank(parsed[required])) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}] ${action} needs a non-empty ${required}`);
  }
  if (NEEDS_TARGET.includes(action) && isBlank(parsed.ref) && isBlank(parsed.selector)) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}] ${action} needs a ref from the last snapshot, or a selector`);
  }
  if (action === "drag" && isBlank(parsed.toRef) && isBlank(parsed.toSelector)) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}] drag needs a drop target (toRef or toSelector)`);
  }
  return parsed;
}

registerApi(new BrowserActionApi());
registerApi(new BrowserOpenApi());
registerApi(new BrowserObserveApi());
registerApi(new BrowserCloseApi());

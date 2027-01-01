import type { ServerResponse } from "node:http";
import { optionalString, requireInteger, requireString, type JsonObject } from "../http";
import { readActions } from "../services/browser/browser-actions";
import { browserSessionManager } from "../services/browser/browser-session-manager";
import { validateScreenshotPath } from "../services/browser/screenshot-service";

/** Validate the whole batch before creating a session or touching the page. */
export async function executeBrowserActions(body: JsonObject, response: ServerResponse) {
  const sessionId = requireInteger(body.sessionId, "sessionId");
  const actions = readActions(body.actions);
  const screenshotPath = actions.at(-1)?.action === "screenshot"
    ? requireString(body.screenshotPath, "screenshotPath")
    : optionalString(body.screenshotPath, "screenshotPath");
  validateScreenshotPath(screenshotPath);

  const session = actions[0].action === "open"
    ? browserSessionManager.getOrCreate(sessionId)
    : browserSessionManager.get(sessionId);
  const controller = new AbortController();
  const cancel = () => controller.abort();
  response.once("close", cancel);
  response.once("timeout", cancel);
  try {
    return await session.execute(actions, screenshotPath, controller.signal);
  } finally {
    response.off("close", cancel);
    response.off("timeout", cancel);
  }
}

export async function closeBrowserSession(body: JsonObject) {
  const sessionId = requireInteger(body.sessionId, "sessionId");
  await browserSessionManager.close(sessionId);
  return { status: "closed", sessionId };
}

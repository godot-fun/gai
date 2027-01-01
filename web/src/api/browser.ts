import type { ServerResponse } from "node:http";
import { requireInteger, type JsonObject } from "../http";
import { readActions } from "../services/browser/browser-actions";
import { browserSessionManager } from "../services/browser/browser-session-manager";
import { readScreenshotOptions } from "../services/browser/screenshot-service";

/** Validate the whole batch before creating a session or touching the page. */
export async function executeBrowserActions(body: JsonObject, response: ServerResponse) {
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

export async function closeBrowserSession(body: JsonObject) {
  const sessionId = requireInteger(body.sessionId, "sessionId");
  await browserSessionManager.close(sessionId);
  return { status: "closed", sessionId };
}

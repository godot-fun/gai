import { HttpError, HttpStatus, requireString, type JsonObject } from "../http";
import { browserService, navigatePage, pageFailure } from "../services/browser/browser-service";
import { captureScreenshot, readScreenshotOptions } from "../services/browser/screenshot-service";
import { parseHttpUrl } from "../utils";

export async function fetchPage(body: JsonObject) {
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

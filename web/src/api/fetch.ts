import { HttpError, HttpStatus, optionalString, requireString, type JsonObject } from "../http";
import { browserService, navigatePage, pageFailure } from "../services/browser/browser-service";
import { captureScreenshot, validateScreenshotPath } from "../services/browser/screenshot-service";
import { parseHttpUrl } from "../utils";

export interface FetchResponse {
  url: string;
  finalUrl: string;
  title: string;
  description: string;
  author: string;
  published: string;
  site: string;
  domain: string;
  language: string;
  favicon: string;
  image: string;
  content: string;
  contentType: "markdown";
  wordCount: number;
  screenshotPath: string;
  screenshotError: string;
}

export async function fetchPage(body: JsonObject): Promise<FetchResponse> {
  const url = requireString(body.url, "url");
  const screenshotPath = optionalString(body.screenshotPath, "screenshotPath");
  validateScreenshotPath(screenshotPath);
  const requestedUrl = parseHttpUrl(url);
  if (requestedUrl === null) throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_URL", "url must be a valid absolute http or https URL");
  const page = await browserService.openPage();
  try {
    await navigatePage(page, requestedUrl.href);
    const content = await browserService.extractPageMarkdown(page);
    const screenshot = await captureScreenshot(page, screenshotPath);
    return {
      url: requestedUrl.href,
      finalUrl: page.url(),
      ...content,
      contentType: "markdown",
      ...screenshot,
    };
  } catch (error) {
    if (error instanceof HttpError) throw error;
    throw pageFailure(error, "Page navigation", "FETCH_FAILED");
  } finally {
    await browserService.releasePage(page);
  }
}

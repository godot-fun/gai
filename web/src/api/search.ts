import type { Page } from "playwright-core";
import { isProxyEnabled } from "../config";
import { HttpError, HttpStatus, optionalString, requireString, type JsonObject } from "../http";
import { browserService, pageFailure } from "../services/browser/browser-service";
import { captureScreenshot, validateScreenshotPath } from "../services/browser/screenshot-service";
import { isBlank, parseHttpUrl } from "../utils";

type SearchEngine = "google" | "bing";

export interface SearchResult extends RawSearchResult {
  position: number;
}

interface RawSearchResult {
  title: string;
  url: string;
  snippet: string;
}

export interface SearchResponse {
  query: string;
  results: SearchResult[];
  screenshotPath: string;
  screenshotError: string;
}

export async function search(body: JsonObject): Promise<SearchResponse> {
  const query = requireString(body.query, "query").trim();
  const count = readCount(body.count);
  const engine = readEngine(body.engine);
  const screenshotPath = optionalString(body.screenshotPath, "screenshotPath");
  validateScreenshotPath(screenshotPath);

  const page = await browserService.openPage();
  try {
    const results = engine === "google"
      ? await searchGoogle(page, query, count)
      : await searchBing(page, query, count);
    const screenshot = await captureScreenshot(page, screenshotPath);
    return { query, results, ...screenshot };
  } catch (error) {
    if (error instanceof HttpError) throw error;
    const engineName = engine === "google" ? "Google" : "Bing";
    throw pageFailure(error, `${engineName} search`, "SEARCH_FAILED");
  } finally {
    await browserService.releasePage(page);
  }
}

async function searchGoogle(page: Page, query: string, count: number): Promise<SearchResult[]> {
  const searchUrl = new URL("https://www.google.com/search");
  searchUrl.searchParams.set("q", query);
  searchUrl.searchParams.set("num", String(count));
  searchUrl.searchParams.set("udm", "14");
  await page.goto(searchUrl.href, { waitUntil: "load" });
  await page.waitForSelector("#search a:has(h3)", { state: "visible" });

  const rawResults = await page.locator("#search a:has(h3)").evaluateAll((anchors) => anchors.map((element) => {
    const anchor = element as HTMLAnchorElement;
    const container = anchor.closest<HTMLElement>(".MjjYud, .g");
    const snippet = container?.querySelector<HTMLElement>(".VwiC3b, .IsZvec, [data-sncf]");
    return {
      title: anchor.querySelector<HTMLElement>("h3")?.textContent?.trim() ?? "",
      url: anchor.href,
      snippet: snippet?.textContent?.trim() ?? "",
    };
  }));

  return normalizeSearchResults(rawResults, count);
}

async function searchBing(page: Page, query: string, count: number): Promise<SearchResult[]> {
  const searchUrl = new URL("https://www.bing.com/search");
  searchUrl.searchParams.set("q", query);
  searchUrl.searchParams.set("count", String(count));
  await page.goto(searchUrl.href, { waitUntil: "domcontentloaded" });
  await page.waitForSelector("#b_results > li.b_algo", { state: "visible" });

  const rawResults = await page.locator("#b_results > li.b_algo").evaluateAll((items) => items.map((item) => {
    const anchor = item.querySelector<HTMLAnchorElement>("h2 a");
    const snippet = item.querySelector<HTMLElement>(".b_caption p, .b_snippet, p");
    return {
      title: anchor?.textContent?.trim() ?? "",
      url: anchor?.href ?? "",
      snippet: snippet?.textContent?.trim() ?? "",
    };
  }));

  return normalizeSearchResults(rawResults, count);
}

/**
 * Drops empty, non-http, and repeated results, and numbers what survives.
 *
 * Dedupe uses the normalized `URL.href`: an engine lists the same target with differently spelled
 * hrefs (`HTTPS://Example.com/x`, a bare host vs. a trailing slash), and comparing the raw strings
 * would report it twice.
 */
export function normalizeSearchResults(rawResults: readonly RawSearchResult[], count: number): SearchResult[] {
  const seen = new Set<string>();
  const results: SearchResult[] = [];
  for (const result of rawResults) {
    if (isBlank(result.title) || isBlank(result.url)) continue;
    const url = parseHttpUrl(result.url);
    if (url === null) continue;
    if (seen.has(url.href)) continue;
    seen.add(url.href);
    results.push({ position: results.length + 1, title: result.title, url: url.href, snippet: result.snippet });
    if (results.length >= count) break;
  }
  return results;
}

/** `count` is required: the tool layer decides it and clamps it, so the server only rejects a wrong type. */
function readCount(value: unknown): number {
  if (typeof value !== "number") throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "count must be a number");
  return value;
}

/** `engine` is optional, but a wrong type is the caller's mistake, not a search failure. */
function readEngine(value: unknown): SearchEngine {
  if (value === undefined) return isProxyEnabled() ? "google" : "bing";
  if (value === "bing" || value === "google") return value;
  throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "engine must be bing or google");
}

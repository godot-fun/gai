import type { Page } from "playwright-core";
import { config } from "../config";
import { HttpError, HttpStatus, requireString, type JsonObject } from "../http";
import { browserService, pageFailure } from "../services/browser/browser-service";
import { captureScreenshot, readScreenshotOptions } from "../services/browser/screenshot-service";
import { isBlank, parseHttpUrl } from "../utils";

type SearchEngine = "google" | "bing";

interface SearchResult extends RawSearchResult {
  position: number;
}

interface RawSearchResult {
  title: string;
  url: string;
  snippet: string;
}

export async function search(body: JsonObject) {
  const query = requireString(body.query, "query").trim();
  const count = readCount(body.count);
  const engine = readEngine(body.engine);
  const options = readScreenshotOptions(body.screenshotPath);

  const page = await browserService.openPage();
  try {
    let results: SearchResult[];
    if (engine === "google") results = await searchGoogle(page, query, count);
    else results = await searchBing(page, query, count);

    const screenshot = await captureScreenshot(page, options);
    return { query, results, ...screenshot };
  } catch (error) {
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
  const selector = "#search a:has(h3)";
  await page.waitForSelector(selector, { state: "visible" });
  const results = await page.locator(selector).evaluateAll(readGoogleResults);
  return normalizeSearchResults(results, count);
}

function readGoogleResults(anchors: Element[]): RawSearchResult[] {
  const results: RawSearchResult[] = [];
  for (const anchor of anchors) {
    if (!(anchor instanceof HTMLAnchorElement)) continue;
    const heading = anchor.querySelector("h3");
    const container = anchor.closest(".MjjYud, .g");
    const snippet = container?.querySelector(".VwiC3b, .IsZvec, [data-sncf]");
    results.push({
      title: heading?.textContent?.trim() ?? "",
      url: anchor.href,
      snippet: snippet?.textContent?.trim() ?? "",
    });
  }
  return results;
}

async function searchBing(page: Page, query: string, count: number): Promise<SearchResult[]> {
  const searchUrl = new URL("https://www.bing.com/search");
  searchUrl.searchParams.set("q", query);
  searchUrl.searchParams.set("count", String(count));
  await page.goto(searchUrl.href, { waitUntil: "domcontentloaded" });
  const selector = "#b_results > li.b_algo";
  await page.waitForSelector(selector, { state: "visible" });
  const results = await page.locator(selector).evaluateAll(readBingResults);
  return normalizeSearchResults(results, count);
}

function readBingResults(items: Element[]): RawSearchResult[] {
  const results: RawSearchResult[] = [];
  for (const item of items) {
    const anchor = item.querySelector("h2 a");
    if (!(anchor instanceof HTMLAnchorElement)) continue;
    const snippet = item.querySelector(".b_caption p, .b_snippet, p");
    results.push({
      title: anchor.textContent.trim(),
      url: anchor.href,
      snippet: snippet?.textContent?.trim() ?? "",
    });
  }
  return results;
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
    if (isBlank(result.title)) continue;
    const url = parseHttpUrl(result.url);
    if (!url || seen.has(url.href)) continue;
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
  if (value === undefined) return config.proxy ? "google" : "bing";
  if (value === "bing" || value === "google") return value;
  throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "engine must be bing or google");
}

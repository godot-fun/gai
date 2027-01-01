import type { Page } from "playwright-core";
import { isBlank, parseHttpUrl } from "../../utils";
import { browserService, pageFailure } from "./browser-service";
import { captureScreenshot, type ScreenshotOptions } from "./screenshot-service";

type SearchEngine = "google" | "bing";

interface SearchResult extends RawSearchResult {
  position: number;
}

interface RawSearchResult {
  title: string;
  url: string;
  snippet: string;
}

export async function searchWeb(query: string, count: number, engine: SearchEngine, options?: ScreenshotOptions) {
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

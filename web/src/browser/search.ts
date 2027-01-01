import { isBlank, parseHttpUrl } from "../utils";
import { browserService, pageFailure } from "./service";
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

const engines = {
  google: {
    name: "Google",
    url: "https://www.google.com/search",
    countParam: "num",
    selector: "#search a:has(h3)",
    readResults: readGoogleResults,
  },
  bing: {
    name: "Bing",
    url: "https://www.bing.com/search",
    countParam: "count",
    selector: "#b_results > li.b_algo",
    readResults: readBingResults,
  },
};

export async function searchWeb(query: string, count: number, engine: SearchEngine, options?: ScreenshotOptions) {
  const settings = engines[engine];
  const url = new URL(settings.url);
  url.searchParams.set("q", query);
  url.searchParams.set(settings.countParam, String(count));
  if (engine === "google") url.searchParams.set("udm", "14");

  const page = await browserService.openPage();
  try {
    const waitUntil = engine === "google" ? "load" : "domcontentloaded";
    await page.goto(url.href, { waitUntil });
    await page.waitForSelector(settings.selector, { state: "visible" });
    const items = await page.locator(settings.selector).evaluateAll(settings.readResults);
    const results = normalizeSearchResults(items, count);
    const screenshot = await captureScreenshot(page, options);
    return { query, results, ...screenshot };
  } catch (error) {
    throw pageFailure(error, settings.name + " search", "SEARCH_FAILED");
  } finally {
    await browserService.releasePage(page);
  }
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

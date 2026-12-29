import { existsSync } from "node:fs";

import { Camoufox } from "camoufox";
import { geoipDeps, getMmdbPath } from "camoufox/dist/geolocation.js";
import { Defuddle, type DefuddleResponse } from "defuddle/node";
import type { BrowserContext, Page } from "playwright-core";

import { config, NAVIGATION_TIMEOUT_MS } from "../../config";
import { HttpError, HttpStatus } from "../../http";
import { isErrorNamed } from "../../utils";
import { controllerReady, windowsLaunchOptions } from "./window-controller";

// ---------------------------------------------------------------------------------------------------------------------
// Page reading

/** How long a page handed out here may keep loading before the caller reads it anyway. */
export const PAGE_SETTLE_TIMEOUT_MS = 5_000;

// ---------------------------------------------------------------------------------------------------------------------
// Errors

/**
 * Turns a failed page operation into the error the agent sees: a Playwright timeout blames the
 * upstream site (504), everything else stays a generic gateway failure (502).
 */
export function pageFailure(error: unknown, what: string, code: string): HttpError {
  if (isErrorNamed(error, "TimeoutError")) return new HttpError(HttpStatus.GATEWAY_TIMEOUT, "NAVIGATION_TIMEOUT", `${what} timed out`);
  console.error(what, error);
  return new HttpError(HttpStatus.BAD_GATEWAY, code, `${what} failed`);
}

// ---------------------------------------------------------------------------------------------------------------------
// GeoIP

/**
 * Camoufox re-downloads GeoIP AIO whenever the installed database is older than
 * its refresh window. Keep the local file and only download when it is missing.
 */
let geoipRefreshSkipped = false;

function skipInstalledGeoipRefresh(): void {
  if (geoipRefreshSkipped) return;
  geoipRefreshSkipped = true;
  const downloadMmdb = geoipDeps.downloadMmdb;
  geoipDeps.downloadMmdb = async (source?: string): Promise<void> => {
    if (existsSync(getMmdbPath("ipv4"))) return;
    await downloadMmdb(source);
  };
}

// ---------------------------------------------------------------------------------------------------------------------
// Browser lifecycle

/** One Firefox window per active task. Closing its last tab creates a fresh about:newtab
 * in the same HWND, discarding the old page's scripts, session storage and history. */
export class BrowserWindowPool {
  private readonly idle: Page[] = [];
  private returning = Promise.resolve();

  constructor(private readonly context: BrowserContext) {
    const launch = context.pages()[0];
    if (launch) this.idle.push(launch);
  }

  async acquire(): Promise<Page> {
    // Prefer a window already being reset over flashing a new one.
    if (!this.idle.length) await this.returning;
    while (this.idle.length) {
      const page = this.idle.pop()!;
      // Leave a window alone if the user navigated it while the toolbar was showing it.
      if (!page.isClosed() && (page.url() === "about:blank" || page.url() === "about:newtab")) return page;
    }
    return this.context.newPage();
  }

  release(page: Page): Promise<void> {
    // Firefox reports the replacement on the context. Only one close can claim it at a time.
    this.returning = this.returning.then(async () => {
      if (page.isClosed() || this.context.isClosed()) return;
      const controller = new AbortController();
      try {
        const [fresh] = await Promise.all([
          this.context.waitForEvent("page", {
            predicate: (candidate) => candidate.url() === "about:newtab",
            timeout: PAGE_SETTLE_TIMEOUT_MS,
            signal: controller.signal,
          }),
          page.close(),
        ]);
        this.idle.push(fresh);
      } catch (error) {
        // A manually closed window or a tab with siblings has no replacement.
        if (!page.isClosed() && !this.context.isClosed()) console.error("Browser window reset failed", error);
      } finally {
        controller.abort();
      }
    });
    return this.returning;
  }
}

export class BrowserService {
  internalWindowControl = false;
  private windows: BrowserWindowPool | null = null;
  private context: BrowserContext | null = null;
  private launching: Promise<BrowserContext> | null = null;

  // Public lifecycle

  async start(): Promise<void> {
    await this.getContext();
  }

  isReady(): boolean {
    return this.context !== null && !this.context.isClosed();
  }

  /** Exclusively owned until releasePage, including across multiple actions in a session. */
  async openPage(): Promise<Page> {
    const context = await this.getContext();
    const page = await (this.windows ? this.windows.acquire() : context.newPage());
    page.setDefaultNavigationTimeout(NAVIGATION_TIMEOUT_MS);
    page.setDefaultTimeout(NAVIGATION_TIMEOUT_MS);
    return page;
  }

  async releasePage(page: Page): Promise<void> {
    if (this.windows && page.context() === this.context) return this.windows.release(page);
    await page.close().catch((error: unknown) => console.error("Browser page close failed", error));
  }

  /** Extracts readable Markdown and metadata from the page's current state. */
  async extractPageMarkdown(page: Page): Promise<DefuddleResponse> {
    return Defuddle(await page.content(), page.url(), { markdown: true, useAsync: false });
  }

  async close(): Promise<void> {
    if (this.launching !== null) await this.launching.catch(() => undefined);
    const context = this.context;
    this.context = null;
    this.windows = null;
    if (context === null) return;
    try {
      await context.close();
    } catch (error) {
      console.error("Camoufox close failed", error);
    }
  }

  // Context management

  private async getContext(): Promise<BrowserContext> {
    if (this.context !== null && !this.context.isClosed()) return this.context;
    // A context whose browser died answers isClosed() before its close event arrives.
    if (this.context !== null) {
      this.context = null;
      this.windows = null;
    }
    // Concurrent callers share one launch, and a failed launch is forgotten so the next one retries.
    const launching = (this.launching ??= this.launch());
    try {
      return await launching;
    } finally {
      this.launching = null;
    }
  }

  /** Reopens the browser after an unexpected close; a failed attempt is retried by the next request. */
  private relaunch(): void {
    void this.getContext().catch((error: unknown) => console.error("Camoufox relaunch failed", error));
  }

  private async launch(): Promise<BrowserContext> {
    try {
      const { context, internalWindowControl } = await this.startBrowser();
      // Drop session-restored extras; keep pages[0] so the context stays alive.
      await Promise.all(context.pages().slice(1).map((page) => page.close().catch(() => undefined)));
      context.on("close", () => {
        // Our own close() has already forgotten the context, so only an unexpected exit relaunches.
        if (this.context !== context) return;
        this.context = null;
        this.windows = null;
        // Closing the last Camoufox window ends the browser process; reopen it right away so the
        // next request finds a working browser instead of waiting for a server restart.
        this.relaunch();
      });
      this.context = context;
      this.internalWindowControl = internalWindowControl;
      if (process.platform === "win32") this.windows = new BrowserWindowPool(context);
      return context;
    } catch (error) {
      console.error("Camoufox launch failed", error);
      throw new HttpError(HttpStatus.SERVICE_UNAVAILABLE, "BROWSER_UNAVAILABLE", "Browser could not be started");
    }
  }

  /** Starts one Camoufox instance. Tests override this seam so no real browser is launched. */
  protected async startBrowser(): Promise<{ context: BrowserContext; internalWindowControl: boolean }> {
    skipInstalledGeoipRefresh();
    const windows = process.platform === "win32"
      ? await windowsLaunchOptions(config.userDataDir).catch((error) => {
        console.error("Camoufox internal window control unavailable, using NativeOS", error);
        return null;
      })
      : null;
    const context = await Camoufox({
      ...windows,
      persistent_context: true,
      user_data_dir: config.userDataDir,
      // Windows keeps real, interactive Firefox windows even while hidden.
      headless: process.platform !== "win32",
      proxy: config.proxy ? { server: config.proxy } : undefined,
      geoip: true,
      // Allow image readback on every origin without Camoufox's Canvas permission prompt.
      canvas_noise: false,
      i_know_what_im_doing: true,
      firefox_user_prefs: {
        ...(process.platform === "win32" ? {
          "browser.link.open_newwindow": 2, // Site popups also get their own window.
          // Firefox implies rel=noopener on target=_blank links, which leaves a popup window
          // without an opener. Camoufox only reports an opener for a new tab in the same window,
          // and with open_newwindow=2 the page opens in a window of its own: Playwright then
          // never fires `popup` on the page that opened it and the click is not followed.
          "dom.targetBlankNoOpener.enabled": false,
          "browser.tabs.closeWindowWithLastTab": false,
          "browser.newtabpage.enabled": false,
          // Camoufox geoip auto-grants site geolocation. Firefox 150+ then opens
          // Windows Location settings when OS location is off. Keep GeoIP for
          // timezone/locale, but never ask Windows or open that settings page.
          "geo.prompt.open_system_prefs": false,
          "geo.provider.use_winrt": false,
          "geo.provider.ms-windows-location": false,
        } : {}),
        "browser.sessionstore.resume_from_crash": false,
        "browser.sessionstore.max_resumed_crashes": 0,
        "browser.startup.page": 0,
      },
    });
    return { context, internalWindowControl: windows !== null && existsSync(controllerReady(config.userDataDir)) };
  }
}

export const browserService = new BrowserService();

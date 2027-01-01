import { mkdir } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import type { Dialog, Download, Page } from "playwright-core";
import { NAVIGATION_TIMEOUT_MS, REQUEST_TIMEOUT_MS } from "../config";
import { HttpError, HttpStatus } from "../http";
import { errorMessage, isTimeoutError, raceTimeout } from "../utils";
import { describeAction, executeAction, type BrowserAction } from "./actions";
import { browserService, PAGE_SETTLE_TIMEOUT_MS } from "./service";
import type { ActionContext, BrowserResult } from "./types";
import { captureScreenshot, type ScreenshotOptions } from "./screenshot-service";

const DEFAULT_ACTION_TIMEOUT_MS = 10_000;
const MAX_ERROR_CHARS = 1_000;
/** Keeps the reply ahead of the HTTP request timeout, so the agent gets the reason instead of a 504. */
const BATCH_TIMEOUT_MS = REQUEST_TIMEOUT_MS - 5_000;
const MIN_BUDGET_MS = 2_000;

/** The time spent waiting in the queue counts against this request too. */
class Batch {
  readonly result: BrowserResult = {
    ok: true, summary: "", completedActions: 0, failedAction: 0, observation: "",
    url: "", title: "", error: "", snapshot: "", markdown: "", dialog: null,
    screenshotPath: "", screenshotError: "",
  };
  readonly signal: AbortSignal;
  private readonly deadline = Date.now() + BATCH_TIMEOUT_MS;

  constructor(private readonly screenshot?: ScreenshotOptions, signal?: AbortSignal) {
    const expiry = AbortSignal.timeout(BATCH_TIMEOUT_MS);
    this.signal = signal ? AbortSignal.any([signal, expiry]) : expiry;
  }

  remaining(): number {
    return this.deadline - Date.now();
  }

  checkTime(): number {
    this.signal.throwIfAborted();
    const remaining = this.remaining();
    if (remaining < MIN_BUDGET_MS) throw new Error("request ran out of time");
    return remaining;
  }

  async capture(page: Page, signal: AbortSignal): Promise<void> {
    // An explicit screenshot also serves as the preview. Don't retry a failed shot.
    if (!this.screenshot || this.result.screenshotPath || this.result.screenshotError) return;
    const remaining = this.remaining();
    if (remaining < MIN_BUDGET_MS) {
      this.result.screenshotError = "No time left for a preview";
      return;
    }
    const shot = await captureScreenshot(page, this.screenshot, remaining, signal);
    this.result.screenshotPath = shot.screenshotPath;
    this.result.screenshotError = shot.screenshotError;
  }
}

export class BrowserSession {
  private page: Page | null = null;
  private queue = Promise.resolve();
  /**
   * The dialog the page is blocked on. A native dialog freezes the whole page, so it is kept
   * unanswered here and the reply reports it; a `dialog` step answers it.
   */
  private pendingDialog: Dialog | null = null;
  private dialogOpened = new AbortController();

  constructor(private readonly openPage = () => browserService.openPage()) {}

  /** One queue entry owns the whole batch, including the final observation and preview. */
  async execute(actions: readonly BrowserAction[], screenshot?: ScreenshotOptions, signal?: AbortSignal): Promise<BrowserResult> {
    const openOnly = actions.length === 1 && actions[0].action === "open";
    const batch = new Batch(openOnly ? undefined : screenshot, signal);
    const task = this.queue.then(() => this.runActions(actions, batch));
    // Report unexpected errors to this caller without blocking the next batch.
    this.queue = task.catch(() => {});
    await task;
    return batch.result;
  }

  /** Closes this session's agent page; the browser itself stays alive for `/fetch` and `/search`. */
  async close(): Promise<void> {
    await this.queue;
    const page = this.page;
    this.page = null;
    this.clearDialog();
    if (page) await browserService.releasePage(page);
  }

  private clearDialog(): void {
    this.pendingDialog = null;
    this.dialogOpened = new AbortController();
  }

  /** Set up the session's first page, a replacement for a closed page, or a popup. */
  private async adoptPage(page: Page): Promise<void> {
    // A listener makes Playwright suppress the OS picker. Only the upload action supplies files.
    page.on("filechooser", () => {});
    try {
      await page.addInitScript(NAME_HELPER);
      await page.evaluate(NAME_HELPER);
    } catch (error) {
      await browserService.releasePage(page);
      throw error;
    }
    this.page = page;
    this.clearDialog();
    // Playwright otherwise discards downloads on shutdown and dismisses dialogs automatically.
    page.on("download", saveDownload);
    page.on("dialog", (dialog) => {
      if (page !== this.page) return;
      this.pendingDialog = dialog;
      this.dialogOpened.abort(new Error(`a ${dialog.type()} dialog is open: answer it with a dialog action first`));
    });
  }

  private async runActions(actions: readonly BrowserAction[], batch: Batch): Promise<void> {
    const { result } = batch;
    const summary: string[] = [];
    for (const step of actions) {
      if (!result.ok) {
        summary.push(`${step.action}(skipped)`);
        continue;
      }
      try {
        const context = await this.createActionContext(step, batch);
        await executeAction(step, context);
        result.completedActions++;
      } catch (failure) {
        result.ok = false;
        result.failedAction = result.completedActions + 1;
        result.error = describeFailure(step.action, failure);
      }
      summary.push(describeAction(step));
    }
    result.summary = summary.join("\n");
    await this.collectResult(batch);
  }

  private async createActionContext(step: BrowserAction, batch: Batch): Promise<ActionContext> {
    let page = this.page;
    if (!page || page.isClosed()) {
      // Do not open a page for an expired or cancelled batch.
      batch.checkTime();
      page = await this.openPage();
      await this.adoptPage(page);
    }
    const limit = step.action === "open" ? NAVIGATION_TIMEOUT_MS : DEFAULT_ACTION_TIMEOUT_MS;
    const timeout = Math.min(limit, batch.checkTime());
    const dialogSignal = this.dialogOpened.signal;
    let signal = batch.signal;
    if (step.action !== "dialog") signal = AbortSignal.any([signal, dialogSignal]);
    signal.throwIfAborted();
    return {
      page, timeout, signal, dialogSignal, result: batch.result,
      capture: () => batch.capture(page, signal),
      adoptPopup: (popup) => this.adoptPopup(page, popup, batch.signal),
      answerDialog: (accept, text) => this.answerDialog(page, accept, text, batch.signal),
    };
  }

  private async adoptPopup(opener: Page, popup: Page, signal: AbortSignal): Promise<void> {
    await popup.waitForLoadState("domcontentloaded", { timeout: PAGE_SETTLE_TIMEOUT_MS, signal }).catch(() => undefined);
    await this.adoptPage(popup);
    await browserService.releasePage(opener);
  }

  /** The final page can be a popup. A native dialog may interrupt either the preview or the title. */
  private async collectResult(batch: Batch): Promise<void> {
    const { result } = batch;
    const page = this.page;
    if (!page || page.isClosed() || batch.signal.aborted) return;
    const signal = AbortSignal.any([batch.signal, this.dialogOpened.signal]);
    if (!signal.aborted) {
      await batch.capture(page, signal);
      if (this.pendingDialog) result.screenshotError = "";
    }
    if (!signal.aborted) {
      try {
        result.title = await raceTimeout(page.title(), batch.remaining(), signal) ?? "";
      } catch {
        // A new dialog can interrupt title collection.
      }
    }
    result.url = page.url();
    if (this.pendingDialog) {
      result.dialog = { type: this.pendingDialog.type(), message: this.pendingDialog.message() };
    }
  }

  /** Firefox may acknowledge an answer before the script resumes or opens its next dialog. */
  private async answerDialog(page: Page, accepted: boolean, text: string, signal: AbortSignal): Promise<void> {
    const dialog = this.pendingDialog;
    if (dialog === null) throw new Error("no dialog is open");
    if (accepted) await dialog.accept(dialog.type() === "prompt" ? text : undefined);
    else await dialog.dismiss();
    if (this.pendingDialog !== dialog) return;
    this.clearDialog();
    const resumed = AbortSignal.any([signal, this.dialogOpened.signal]);
    await raceTimeout(page.evaluate(() => true), PAGE_SETTLE_TIMEOUT_MS, resumed).catch(() => undefined);
  }
}

/** Page-side shim required by esbuild's `keepNames` transform. */
const NAME_HELPER = "globalThis.__name = globalThis.__name || ((target) => target)";

/** Saves one download into the OS Downloads folder under the name the site suggested. */
async function saveDownload(download: Download): Promise<void> {
  try {
    const dir = path.join(os.homedir(), "Downloads");
    const name = path.basename(download.suggestedFilename()) || "download";
    await mkdir(dir, { recursive: true });
    await download.saveAs(path.join(dir, name));
  } catch (error) {
    console.error("Download save failed", error);
  }
}

/** Playwright appends a call log full of noise; the first line is the part the model can act on. */
function describeFailure(action: string, failure: unknown): string {
  const message = errorMessage(failure);
  const reason = message.split("\nCall log:", 1)[0].trim();
  const timeout = isTimeoutError(failure) ? "timeout: " : "";
  const text = `${action} failed: ${timeout}${reason}`;
  return text.length > MAX_ERROR_CHARS ? `${text.slice(0, MAX_ERROR_CHARS)}…` : text;
}

/** Each chat session opens its own page on first use. */
export class BrowserSessionManager {
  private readonly sessions = new Map<number, BrowserSession>();

  get(sessionId: number): BrowserSession {
    const session = this.sessions.get(sessionId);
    if (session === undefined) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "BROWSER_SESSION_NOT_FOUND", "No page is open in this session. Start the actions array with open.");
    }
    return session;
  }

  /** Returns the existing session or creates it without opening a page yet. */
  getOrCreate(sessionId: number): BrowserSession {
    const existing = this.sessions.get(sessionId);
    if (existing !== undefined) return existing;

    const session = new BrowserSession();
    this.sessions.set(sessionId, session);
    return session;
  }

  async close(sessionId: number): Promise<void> {
    const session = this.sessions.get(sessionId);
    if (session === undefined) return;
    this.sessions.delete(sessionId);
    await session.close();
  }

  async closeAll(): Promise<void> {
    const closing = [];
    for (const session of this.sessions.values()) closing.push(session.close());
    this.sessions.clear();
    await Promise.all(closing);
  }
}

export const browserSessionManager = new BrowserSessionManager();

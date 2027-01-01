import { mkdir } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import type { Dialog, Download, Page } from "playwright-core";
import { NAVIGATION_TIMEOUT_MS, REQUEST_TIMEOUT_MS } from "../../config";
import { errorMessage, isErrorNamed, raceTimeout } from "../../utils";
import type { BrowserAction } from "./browser-actions";
import { browserService, PAGE_SETTLE_TIMEOUT_MS } from "./browser-service";
import type { ActionContext, BrowserResult } from "./browser-types";
import { captureScreenshot } from "./screenshot-service";

const DEFAULT_ACTION_TIMEOUT_MS = 10_000;
const MAX_ERROR_CHARS = 1_000;
/** Keeps the reply ahead of the HTTP request timeout, so the agent gets the reason instead of a 504. */
const BUDGET_MARGIN_MS = 5_000;
const MIN_BUDGET_MS = 2_000;

/** The time spent waiting in the queue counts against this request too. */
class Batch {
  readonly result: BrowserResult = {
    ok: true, summary: "", completedActions: 0, failedAction: 0, observation: "",
    url: "", title: "", error: "", snapshot: "", markdown: "", dialog: null,
    screenshotPath: "", screenshotError: "",
  };
  readonly signal: AbortSignal;
  private readonly deadline: number;

  constructor(readonly screenshotPath?: string, signal?: AbortSignal) {
    const budget = REQUEST_TIMEOUT_MS - BUDGET_MARGIN_MS;
    this.deadline = Date.now() + budget;
    const expiry = AbortSignal.timeout(budget);
    this.signal = signal ? AbortSignal.any([signal, expiry]) : expiry;
  }

  remaining(): number {
    return this.deadline - Date.now();
  }

  actionTimeout(limit: number): number {
    this.signal.throwIfAborted();
    const remaining = this.remaining();
    if (remaining < MIN_BUDGET_MS) throw new Error("request ran out of time");
    return Math.min(remaining, limit);
  }

  async capture(page: Page, signal: AbortSignal): Promise<void> {
    const remaining = this.remaining();
    if (remaining < MIN_BUDGET_MS) {
      this.result.screenshotError = "No time left for a preview";
      return;
    }
    Object.assign(this.result, await captureScreenshot(page, this.screenshotPath, remaining, signal));
  }
}

export class BrowserSession {
  private page: Page | null = null;
  private queue: Promise<void> = Promise.resolve();
  private readonly openPage: () => Promise<Page>;
  /**
   * The dialog the page is blocked on. A native dialog freezes the whole page, so it is kept
   * unanswered here and the reply reports it; a `dialog` step answers it.
   */
  private pendingDialog: Dialog | null = null;
  private dialogOpened = new AbortController();

  constructor(openPage: () => Promise<Page> = () => browserService.openPage()) {
    this.openPage = openPage;
  }

  /** One queue entry owns the whole batch, including the final observation and preview. */
  execute(actions: readonly BrowserAction[], screenshotPath?: string, signal?: AbortSignal): Promise<BrowserResult> {
    const batch = new Batch(screenshotPath, signal);
    const task = this.queue.then(() => this.runActions(actions, batch));
    this.queue = task.then(() => undefined, () => undefined);
    return task;
  }

  /** Closes this session's agent page; the browser itself stays alive for `/fetch` and `/search`. */
  async close(): Promise<void> {
    await this.queue;
    const page = this.page;
    this.page = null;
    this.pendingDialog = null;
    if (page) await browserService.releasePage(page);
  }

  /** Set up the session's first page, a replacement for a closed page, or a popup. */
  private async adoptPage(page: Page): Promise<Page> {
    // A listener makes Playwright suppress the OS picker. Only Upload supplies files.
    page.on("filechooser", () => {});
    try {
      await installNameHelper(page);
    } catch (error) {
      await browserService.releasePage(page);
      throw error;
    }
    this.page = page;
    this.pendingDialog = null;
    this.dialogOpened = new AbortController();
    // Playwright otherwise discards downloads on shutdown and dismisses dialogs automatically.
    page.on("download", (download) => void saveDownload(download));
    page.on("dialog", (dialog) => {
      if (page !== this.page) return;
      this.pendingDialog = dialog;
      this.dialogOpened.abort(new Error(`a ${dialog.type()} dialog is open: answer it with a dialog action first`));
    });
    return page;
  }

  private async runActions(actions: readonly BrowserAction[], batch: Batch): Promise<BrowserResult> {
    const { result } = batch;
    const summary: string[] = [];
    for (const action of actions) {
      if (!result.ok) {
        summary.push(`${action.action}(skipped)`);
        continue;
      }
      try {
        const context = await this.createActionContext(action, batch);
        await action.execute(context);
        result.completedActions++;
      } catch (failure) {
        result.ok = false;
        result.failedAction = result.completedActions + 1;
        result.error = describeFailure(action.action, failure);
      }
      summary.push(action.toString());
    }
    result.summary = summary.join("\n");
    const openOnly = actions.length === 1 && actions[0].action === "open";
    return this.collectResult(batch, openOnly);
  }

  private async createActionContext(action: BrowserAction, batch: Batch): Promise<ActionContext> {
    const limit = action.action === "open" ? NAVIGATION_TIMEOUT_MS : DEFAULT_ACTION_TIMEOUT_MS;
    let timeout = batch.actionTimeout(limit);
    let page = this.page;
    if (!page || page.isClosed()) {
      page = await this.adoptPage(await this.openPage());
      timeout = batch.actionTimeout(limit);
    }
    const dialogSignal = this.dialogOpened.signal;
    const signal = action.action === "dialog" ? batch.signal : AbortSignal.any([batch.signal, dialogSignal]);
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
  private async collectResult(batch: Batch, openOnly: boolean): Promise<BrowserResult> {
    const { result } = batch;
    const page = this.page;
    if (!page || page.isClosed() || batch.signal.aborted) return result;
    const signal = AbortSignal.any([batch.signal, this.dialogOpened.signal]);
    if (!signal.aborted && batch.screenshotPath && !openOnly && !result.screenshotPath && !result.screenshotError) {
      await batch.capture(page, signal);
      if (this.pendingDialog) result.screenshotError = "";
    }
    if (!signal.aborted) {
      result.title = await raceTimeout(page.title(), batch.remaining(), signal).catch(() => "") ?? "";
    }
    result.url = page.url();
    if (this.pendingDialog) {
      result.dialog = { type: this.pendingDialog.type(), message: this.pendingDialog.message() };
    }
    return result;
  }

  /** Firefox may acknowledge an answer before the script resumes or opens its next dialog. */
  private async answerDialog(page: Page, accepted: boolean, text: string, signal: AbortSignal): Promise<void> {
    const dialog = this.pendingDialog;
    if (dialog === null) throw new Error("no dialog is open");
    if (accepted) await dialog.accept(dialog.type() === "prompt" ? text : undefined);
    else await dialog.dismiss();
    if (this.pendingDialog !== dialog) return;
    this.pendingDialog = null;
    this.dialogOpened = new AbortController();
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

/** Installs the shim in the current document and future navigations. */
async function installNameHelper(page: Page): Promise<void> {
  await page.addInitScript(NAME_HELPER);
  await page.evaluate(NAME_HELPER);
}

/** Playwright appends a call log full of noise; the first line is the part the model can act on. */
function describeFailure(action: string, failure: unknown): string {
  const message = errorMessage(failure);
  const reason = message.split("\nCall log:")[0]?.trim() ?? message;
  const timeout = isErrorNamed(failure, "TimeoutError") ? "timeout: " : "";
  const text = `${action} failed: ${timeout}${reason}`;
  return text.length > MAX_ERROR_CHARS ? `${text.slice(0, MAX_ERROR_CHARS)}…` : text;
}

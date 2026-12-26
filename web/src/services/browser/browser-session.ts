import { mkdir, stat } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import type { Dialog, Download, Locator, Page } from "playwright-core";
import { NAVIGATION_TIMEOUT_MS, REQUEST_TIMEOUT_MS } from "../../config";
import { errorMessage, isBlank, isErrorNamed, raceTimeout, requireHttpUrl, trimOrEmpty } from "../../utils";
import { browserService, PAGE_SETTLE_TIMEOUT_MS } from "./browser-service";
import { type BrowserObserveMode, type BrowserResult, type BrowserStep } from "./browser-types";
import { maskPasswords, pruneSnapshot, secretValueRefs, shortenUrls } from "./aria";
import { captureScreenshot } from "./screenshot-service";
import { EMPTY_PAGE_SNAPSHOT, truncateSnapshot } from "./snapshot";

const DEFAULT_STEP_TIMEOUT_MS = 10_000;
const MAX_ERROR_CHARS = 1_000;
/** Keeps the reply ahead of the HTTP request timeout, so the agent gets the reason instead of a 504. */
const BUDGET_MARGIN_MS = 5_000;
const MIN_BUDGET_MS = 2_000;
/** A capture that lands mid-document is retried once after the page settles. */
const SNAPSHOT_ATTEMPTS = 2;
/**
 * The grace a click gets for its `popup` event. A popup that reuses a warm browser window lands
 * within a few milliseconds, but the first one can take over a second to create its window.
 */
const POPUP_EVENT_WAIT_MS = 1_500;
const SNAPSHOT_RETRY_DELAY_MS = 300;
/** A reply that captured nothing, because no path was given or a dialog froze the page. */
const NO_SCREENSHOT = { screenshotPath: "", screenshotError: "" };

/** Maps common key names to Playwright names. */
const KEY_ALIASES: Readonly<Record<string, string>> = {
  ctrl: "Control",
  control: "Control",
  cmd: "Meta",
  command: "Meta",
  meta: "Meta",
  super: "Meta",
  win: "Meta",
  alt: "Alt",
  option: "Alt",
  opt: "Alt",
  shift: "Shift",
  esc: "Escape",
  escape: "Escape",
  return: "Enter",
  enter: "Enter",
  tab: "Tab",
  space: "Space",
  spacebar: "Space",
  backspace: "Backspace",
  del: "Delete",
  delete: "Delete",
  ins: "Insert",
  left: "ArrowLeft",
  right: "ArrowRight",
  up: "ArrowUp",
  down: "ArrowDown",
  pageup: "PageUp",
  pagedown: "PageDown",
  home: "Home",
  end: "End",
};

/** Translates `Alt+Left` into `Alt+ArrowLeft`; unknown parts are passed through untouched. */
export function normalizeKey(raw: string): string {
  const parts = raw.split("+").map((part) => part.trim()).filter((part) => !isBlank(part));
  if (parts.length === 0) return trimOrEmpty(raw);
  const lastIndex = parts.length - 1;
  return parts
    .map((part, index) => {
      const alias = KEY_ALIASES[part.toLowerCase()];
      if (alias !== undefined) return alias;
      // Function keys are spelled `F5`, not `f5`.
      return index === lastIndex && /^f\d{1,2}$/i.test(part) ? part.toUpperCase() : part;
    })
    .join("+");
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

  constructor(openPage: () => Promise<Page> = () => browserService.openPage()) {
    this.openPage = openPage;
  }

  /** Opens one URL on the shared page. Reading the result is an explicit observe operation. */
  open(url: string): Promise<BrowserResult> {
    return this.enqueue(async (page) => {
      const refusal = this.dialogRefusal();
      if (refusal !== null) return this.result(page, refusal);
      let error = "";
      try {
        await this.goto(page, url, NAVIGATION_TIMEOUT_MS);
      } catch (failure) {
        error = describeFailure("open", failure);
      }
      return this.result(page, error);
    });
  }

  /** Reads one representation of the current page without changing it. */
  observe(mode: BrowserObserveMode, screenshotPath?: string): Promise<BrowserResult> {
    return this.enqueue(async (page) => {
      const refusal = this.dialogRefusal();
      if (refusal !== null) return this.result(page, refusal);
      const snapshot = mode === "elements" ? await this.takeSnapshot(page) : "";
      const markdown = mode === "markdown" ? (await browserService.extractPageMarkdown(page)).content : "";
      const screenshot = await captureScreenshot(page, screenshotPath);
      return this.result(page, "", snapshot, markdown, screenshot);
    });
  }

  /** Runs mutations and captures the final state. */
  act(steps: readonly BrowserStep[], screenshotPath: string): Promise<BrowserResult> {
    return this.enqueue((page) => this.runSteps(page, steps, screenshotPath));
  }

  /** Operations share one page, so a second request must not interleave. */
  private enqueue(operation: (page: Page) => Promise<BrowserResult>): Promise<BrowserResult> {
    const task = this.queue.then(async () => operation(await this.currentPage()));
    // The queue only needs the settled state; the result (and the failure) travel through `task`.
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

  private async currentPage(): Promise<Page> {
    if (this.page !== null && !this.page.isClosed()) return this.page;
    const page = await this.openPage();
    try {
      await installNameHelper(page);
      this.watchPage(page);
    } catch (error) {
      await browserService.releasePage(page);
      throw error;
    }
    this.page = page;
    return page;
  }

  private async runSteps(page: Page, steps: readonly BrowserStep[], screenshotPath: string): Promise<BrowserResult> {
    const deadline = Date.now() + REQUEST_TIMEOUT_MS - BUDGET_MARGIN_MS;
    let error = "";
    for (const step of steps) {
      // A frozen page takes only the step that answers the dialog.
      const refusal = step.action === "dialog" ? null : this.dialogRefusal();
      if (refusal !== null) {
        error = refusal;
        break;
      }
      const remaining = deadline - Date.now();
      if (remaining < MIN_BUDGET_MS) {
        error = `the request ran out of time before: ${step.action}`;
        break;
      }
      try {
        await this.applyStep(page, step, Math.min(remaining, DEFAULT_STEP_TIMEOUT_MS));
        page = await this.currentPage();
      } catch (failure) {
        error = describeFailure(step.action, failure);
        break;
      }
    }

    // A click may promote a newly opened tab to the shared page. Report and capture that final page,
    // not the page on which the batch started. A page frozen by a dialog cannot be shot at all.
    const screenshot = this.pendingDialog === null ? await captureScreenshot(page, screenshotPath) : NO_SCREENSHOT;
    return this.result(page, error, "", "", screenshot);
  }

  private async result(
    page: Page,
    error: string,
    snapshot = "",
    markdown = "",
    screenshot = NO_SCREENSHOT,
  ): Promise<BrowserResult> {
    const dialog = this.pendingDialog;
    return {
      ok: error === "",
      url: page.url(),
      // A dialog blocks every page call, so the title waits for the answer.
      title: dialog === null ? await page.title().catch(() => "") : "",
      error,
      snapshot,
      markdown,
      dialog: dialog === null ? null : { type: dialog.type(), message: dialog.message() },
      ...screenshot,
    };
  }

  /**
   * Watches for the two events the session answers itself instead of the page. Left alone,
   * Playwright keeps a download under a GUID name in its temp folder and deletes it when the
   * browser closes — saving it is the only way the file reaches the user — and it dismisses every
   * dialog on its own, which answers the page without the agent ever seeing it.
   */
  private watchPage(page: Page): void {
    page.on("download", (download) => void saveDownload(download));
    page.on("dialog", (dialog) => {
      this.pendingDialog = dialog;
    });
  }

  /** The refusal every operation but a dialog answer gets while the page is frozen. */
  private dialogRefusal(): string | null {
    const dialog = this.pendingDialog;
    return dialog === null ? null : `a ${dialog.type()} dialog is open: answer it with a dialog step first`;
  }

  private async applyStep(page: Page, step: BrowserStep, timeout: number): Promise<void> {
    switch (step.action) {
      case "click":
        await this.click(page, step, timeout);
        return;
      case "type":
        await this.withTarget(page, step, (target) => target.fill(step.text ?? "", { timeout }));
        return;
      case "press":
        await this.press(page, step, timeout);
        return;
      case "hover":
        await this.withTarget(page, step, (target) => target.hover({ timeout }));
        return;
      case "hold":
        await this.withTarget(page, step, (target) => target.click({ delay: 1_000, timeout }));
        return;
      case "drag": {
        const source = await this.resolveTarget(page, step);
        const target = await this.resolveTarget(page, { ref: step.toRef, selector: step.toSelector });
        // Sortable controls can use the first move to start dragging and later moves to pick the target.
        await source.dragTo(target, { timeout, steps: 5 });
        return;
      }
      case "select":
        await this.withTarget(page, step, (target) => target.selectOption(step.value ?? "", { timeout }));
        return;
      case "upload":
        await this.upload(page, step, timeout);
        return;
      case "scroll":
        await this.scroll(page, step, timeout);
        return;
      case "dialog":
        await this.answerDialog(step.value === "accept", step.text ?? "");
        return;
      case "back":
        await page.goBack({ waitUntil: "domcontentloaded", timeout });
        return;
      case "forward":
        await page.goForward({ waitUntil: "domcontentloaded", timeout });
        return;
      case "reload":
        await page.reload({ waitUntil: "domcontentloaded", timeout });
        return;
    }
  }

  /** Answers the dialog the page is blocked on; only a prompt has a field for the text. */
  private async answerDialog(accepted: boolean, text: string): Promise<void> {
    const dialog = this.pendingDialog;
    if (dialog === null) throw new Error("no dialog is open");
    if (accepted) await dialog.accept(dialog.type() === "prompt" ? text : undefined);
    else await dialog.dismiss();
    this.pendingDialog = null;
  }

  private async upload(page: Page, step: BrowserStep, timeout: number): Promise<void> {
    const files = step.files;
    if (!files?.length) throw new Error("upload requires files");
    for (const file of files) {
      if (!(await stat(file)).isFile()) throw new Error(`Expected a regular file: ${file}`);
    }
    await this.withTarget(page, step, async (target) => {
      const isInput = (element: Element) => element.matches('input[type="file"]');
      if (await target.evaluate(isInput, undefined, { timeout })) {
        await target.setInputFiles(files, { timeout });
        return;
      }

      const controller = new AbortController();
      try {
        const [chooser] = await Promise.all([
          page.waitForEvent("filechooser", { timeout, signal: controller.signal }),
          target.click({ timeout }),
        ]);
        await chooser.setFiles(files, { timeout });
      } finally {
        controller.abort();
      }
    });
  }

  private async goto(page: Page, rawUrl: string, timeout: number): Promise<void> {
    const url = requireHttpUrl(rawUrl);
    await page.goto(url.href, { waitUntil: "domcontentloaded", timeout });
    // `load` is best effort: a chatty page keeps requests open forever and must not fail the step.
    await page.waitForLoadState("load", { timeout: Math.min(timeout, PAGE_SETTLE_TIMEOUT_MS) }).catch(() => undefined);
  }

  /** Clicks the target and follows a popup (`target=_blank`) the click opened. */
  private async click(page: Page, step: BrowserStep, timeout: number): Promise<void> {
    // Popups belong to the page that opened them: other sessions share the browser context and open
    // tabs of their own, so a context-wide page diff would adopt their new tab.
    let popup: Page | undefined;
    const arrived = Promise.withResolvers<void>();
    const onPopup = (opened: Page): void => {
      popup ??= opened;
      arrived.resolve();
    };
    page.on("popup", onPopup);
    try {
      await this.withTarget(page, step, (target) => target.click({ timeout }));
      // The popup event lands after the click returns: at once when a window is already warm,
      // otherwise once the new window exists. The grace tells a popup click apart from one that
      // opens nothing.
      await raceTimeout(arrived.promise, POPUP_EVENT_WAIT_MS);
    } finally {
      page.off("popup", onPopup);
    }
    if (popup === undefined || popup.isClosed()) return;
    await popup.waitForLoadState("domcontentloaded", { timeout: PAGE_SETTLE_TIMEOUT_MS }).catch(() => undefined);
    await installNameHelper(popup);
    this.watchPage(popup);
    this.page = popup;
    await browserService.releasePage(page);
  }

  private async press(page: Page, step: BrowserStep, timeout: number): Promise<void> {
    const key = normalizeKey(step.key ?? "");
    if (key === "") throw new Error("press needs a key, for example Enter, Escape, or Alt+Left");
    if (step.ref === undefined && step.selector === undefined) {
      await page.keyboard.press(key);
      return;
    }
    await this.withTarget(page, step, (target) => target.press(key, { timeout }));
  }

  /** One viewport per step: the model cannot know pixel sizes, and a viewport is what it sees. */
  private async scroll(page: Page, step: BrowserStep, timeout: number): Promise<void> {
    if (step.ref !== undefined || step.selector !== undefined) {
      await this.withTarget(page, step, (target) => target.scrollIntoViewIfNeeded({ timeout }));
      return;
    }
    await page.evaluate((up: boolean) => {
      // 0.9 keeps the last line of the previous screen visible, so nothing is skipped unseen.
      window.scrollBy(0, (up ? -1 : 1) * window.innerHeight * 0.9);
    }, step.direction === "up");
  }

  /** Runs against a locator, whichever way the step named its element. */
  private async withTarget<T>(page: Page, step: BrowserStep, run: (target: Locator) => Promise<T>): Promise<T> {
    return run(await this.resolveTarget(page, step));
  }

  /** Resolves a snapshot ref or selector to the first matching element. */
  private async resolveTarget(page: Page, step: Pick<BrowserStep, "ref" | "selector">): Promise<Locator> {
    if (step.ref !== undefined) {
      const ref = trimOrEmpty(step.ref);
      if (ref === "") throw new Error("the step needs a ref from the last snapshot, or a CSS selector");
      // Playwright keeps the ref registry itself, iframe prefixes included: a gone element is a miss.
      const locator = page.locator(`aria-ref=${ref}`).first();
      if ((await locator.count().catch(() => 0)) === 0) {
        throw new Error(`ref ${ref} is stale: the page changed since the last snapshot, take a new snapshot first`);
      }
      return locator;
    }
    const selector = trimOrEmpty(step.selector);
    if (selector === "") throw new Error("the step needs a ref from the last snapshot, or a CSS selector");
    const locator = page.locator(selector).first();
    if ((await locator.count()) === 0) throw new Error(`no element matches selector: ${selector}`);
    return locator;
  }

  /** Collects a snapshot, retrying once when the page is still loading. */
  private async takeSnapshot(page: Page): Promise<string> {
    // A step that navigated may still be parsing; waiting here is what replaces a model-driven `wait`.
    await waitForDocument(page);
    let text = "";
    for (let attempt = 0; attempt < SNAPSHOT_ATTEMPTS; attempt += 1) {
      // An empty snapshot usually means the document is still parsing or about to be replaced.
      if (attempt > 0) await page.waitForTimeout(SNAPSHOT_RETRY_DELAY_MS);
      text = await readAriaSnapshot(page);
      if (text.trim() !== "") break;
    }
    if (text.trim() === "") return EMPTY_PAGE_SNAPSHOT;
    const elements = pruneSnapshot(text);
    if (elements === "") return EMPTY_PAGE_SNAPSHOT;
    return truncateSnapshot(maskPasswords(shortenUrls(elements, page.url()), await this.passwordRefs(page, elements)));
  }

  /** A typed secret must never travel back to the model, whatever the field is labelled. */
  private async passwordRefs(page: Page, text: string): Promise<Set<string>> {
    const masked = new Set<string>();
    await Promise.all(secretValueRefs(text).map(async (ref) => {
      const isPassword = await page
        .locator(`aria-ref=${ref}`)
        .evaluate((element: Element) => element instanceof HTMLInputElement && element.type === "password", undefined, {
          timeout: PAGE_SETTLE_TIMEOUT_MS,
        })
        .catch(() => false);
      if (isPassword) masked.add(ref);
    }));
    return masked;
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

/** Waits for a document that is still loading, so the next capture reads real content. */
async function waitForDocument(page: Page): Promise<void> {
  await page.waitForLoadState("domcontentloaded", { timeout: PAGE_SETTLE_TIMEOUT_MS }).catch(() => undefined);
}

/**
 * Playwright's agent-facing aria snapshot of the whole document: it prunes the tree, inlines iframe
 * content and hands out `[ref=...]` handles that `aria-ref=` selectors resolve again.
 */
async function readAriaSnapshot(page: Page): Promise<string> {
  try {
    return await page.locator("body").ariaSnapshot({ mode: "ai", timeout: PAGE_SETTLE_TIMEOUT_MS });
  } catch (error) {
    // A document without a body (an XML or SVG response) has nothing to read.
    console.error("Browser aria snapshot failed", error);
    return "";
  }
}

/** Playwright appends a call log full of noise; the first line is the part the model can act on. */
function describeFailure(action: string, failure: unknown): string {
  const message = errorMessage(failure);
  const reason = message.split("\nCall log:")[0]?.trim() ?? message;
  const timeout = isErrorNamed(failure, "TimeoutError") ? "timeout: " : "";
  const text = `${action} failed: ${timeout}${reason}`;
  return text.length > MAX_ERROR_CHARS ? `${text.slice(0, MAX_ERROR_CHARS)}…` : text;
}

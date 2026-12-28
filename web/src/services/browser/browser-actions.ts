import { stat } from "node:fs/promises";
import path from "node:path";
import type { Locator, Page } from "playwright-core";
import { HttpError, HttpStatus, optionalString, requireString } from "../../http";
import { errorMessage, isBlank, isOneOf, parseHttpUrl, raceTimeout, trimOrEmpty } from "../../utils";
import { browserService, PAGE_SETTLE_TIMEOUT_MS } from "./browser-service";
import type { BrowserResult } from "./browser-types";
import { takeSnapshot } from "./snapshot";

type Fields = Record<string, unknown>;
type BrowserActionName = keyof typeof ACTIONS;

export interface ActionContext {
  page: Page;
  timeout: number;
  signal: AbortSignal;
  dialogSignal: AbortSignal;
  result: BrowserResult;
  capture(): Promise<void>;
  adoptPopup(popup: Page): Promise<void>;
  answerDialog(accept: boolean, text: string): Promise<void>;
}

/** Constructors parse their own fields before the session is acquired. Only execute touches the live page. */
export abstract class BrowserAction {
  constructor(readonly action: BrowserActionName, _data: Fields) {}

  validateContext(_isLast: boolean): void {}

  abstract execute(context: ActionContext): Promise<void>;
}

// Observations

abstract class ObservationAction extends BrowserAction {
  override validateContext(isLast: boolean): void {
    if (!isLast) throw new Error(`${this.action} must be last`);
  }
}

class Elements extends ObservationAction {
  async execute({ page, result, timeout, signal }: ActionContext): Promise<void> {
    result.snapshot = await takeSnapshot(page, Math.min(timeout, PAGE_SETTLE_TIMEOUT_MS), signal);
    result.observation = "elements";
  }
}

class Markdown extends ObservationAction {
  async execute({ page, result, timeout, signal }: ActionContext): Promise<void> {
    const markdown = await raceTimeout(browserService.extractPageMarkdown(page), timeout, signal);
    if (!markdown) throw new Error("timed out reading the page");
    result.markdown = markdown.content;
    result.observation = "markdown";
  }
}

class Screenshot extends ObservationAction {
  async execute({ result, capture }: ActionContext): Promise<void> {
    await capture();
    if (!result.screenshotPath) throw new Error(result.screenshotError || "missing screenshotPath");
    result.observation = "screenshot";
  }
}

// Navigation

class Open extends BrowserAction {
  readonly url: string;

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    const raw = requireString(data.url, "url").trim();
    const url = parseHttpUrl(raw);
    if (url === null || !/^https?:\/\//i.test(raw)) throw new Error("url must be an absolute HTTP or HTTPS URL");
    this.url = url.href;
  }

  async execute({ page, timeout, signal }: ActionContext): Promise<void> {
    await page.goto(this.url, { waitUntil: "domcontentloaded", timeout, signal });
    // A chatty page can keep requests open forever. Waiting for load is best effort.
    await page.waitForLoadState("load", { timeout: Math.min(timeout, PAGE_SETTLE_TIMEOUT_MS), signal }).catch(() => undefined);
  }
}

class Back extends BrowserAction {
  async execute({ page, timeout, signal }: ActionContext): Promise<void> {
    await page.goBack({ waitUntil: "domcontentloaded", timeout, signal });
  }
}

class Forward extends BrowserAction {
  async execute({ page, timeout, signal }: ActionContext): Promise<void> {
    await page.goForward({ waitUntil: "domcontentloaded", timeout, signal });
  }
}

class Reload extends BrowserAction {
  async execute({ page, timeout, signal }: ActionContext): Promise<void> {
    await page.reload({ waitUntil: "domcontentloaded", timeout, signal });
  }
}

// Element targets

interface Target {
  ref: string;
  selector: string;
}

function readTarget(data: Fields, drop = false): Target | null {
  const refKey = drop ? "toRef" : "ref";
  const selectorKey = drop ? "toSelector" : "selector";
  const ref = trimOrEmpty(optionalString(data[refKey], refKey));
  const selector = trimOrEmpty(optionalString(data[selectorKey], selectorKey));
  return ref || selector ? { ref, selector } : null;
}

/** Resolve on the current page at execution time. A stale ref must never fall back to another element. */
async function resolveTarget(page: Page, { ref, selector }: Target): Promise<Locator> {
  const locator = page.locator(ref ? `aria-ref=${ref}` : selector).first();
  // Playwright waits for a selector to appear. A snapshot ref is tied to the original node.
  if (ref && (await locator.count().catch(() => 0)) === 0) {
    throw new Error(`ref ${ref} is stale: the page changed since the last snapshot, use elements to refresh refs`);
  }
  return locator;
}

abstract class TargetAction extends BrowserAction {
  readonly target: Target;

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    const target = readTarget(data);
    if (!target) throw new Error("needs a ref from elements or a selector");
    this.target = target;
  }

  async execute(context: ActionContext): Promise<void> {
    const target = await resolveTarget(context.page, this.target);
    return this.executeTarget(target, context);
  }

  abstract executeTarget(target: Locator, context: ActionContext): Promise<void>;
}

// Mouse

// Firefox can create a new window well after click() resolves. Keep the full grace for
// explicit window targets and scripted opens, and a shorter grace for ordinary controls.
const POPUP_EVENT_WAIT_MS = 1_500;
const CLICK_SETTLE_MS = 300;

function expectsPopup(element: Element): boolean {
  // Scripts can register delegated handlers with no visible hint on the clicked node.
  // Avoid scanning script bodies or patching window.open in the page.
  if (document.scripts.length) return true;
  const target = element.closest("[formtarget]")?.getAttribute("formtarget")
    ?? element.closest("a[target],area[target],form[target]")?.getAttribute("target")
    ?? document.querySelector("base[target]")?.getAttribute("target");
  if (target && !/^_(self|parent|top)$/i.test(target)) return true;
  const handler = element.closest("[onclick]")?.getAttribute("onclick") ?? "";
  return /\b(open|setTimeout|setInterval)\b/.test(handler);
}

class Click extends TargetAction {
  async executeTarget(target: Locator, { page, timeout, adoptPopup, signal, dialogSignal }: ActionContext): Promise<void> {
    const popupExpected = await target.evaluate(expectsPopup, undefined, { timeout, signal });
    const destination = Promise.withResolvers<Page | undefined>();
    const onNavigation = (): void => destination.resolve(undefined);
    let popup: Page | undefined;
    page.on("popup", destination.resolve);
    page.on("domcontentloaded", onNavigation);
    try {
      await target.click({ timeout, signal });
      popup = await raceTimeout(destination.promise, popupExpected ? POPUP_EVENT_WAIT_MS : CLICK_SETTLE_MS, signal);
    } catch (error) {
      // Firefox can keep the click pending until its native dialog is answered.
      if (!dialogSignal.aborted) throw error;
    } finally {
      page.off("popup", destination.resolve);
      page.off("domcontentloaded", onNavigation);
    }
    if (popup && !popup.isClosed()) await adoptPopup(popup);
  }
}

class Hover extends TargetAction {
  async executeTarget(target: Locator, { timeout, signal }: ActionContext): Promise<void> {
    await target.hover({ timeout, signal });
  }
}

class Hold extends TargetAction {
  async executeTarget(target: Locator, { timeout, signal }: ActionContext): Promise<void> {
    await target.click({ delay: 1_000, timeout, signal });
  }
}

class Drag extends TargetAction {
  readonly drop: Target;

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    const drop = readTarget(data, true);
    if (!drop) throw new Error("needs a drop target (toRef or toSelector)");
    this.drop = drop;
  }

  async executeTarget(source: Locator, { page, timeout, signal }: ActionContext): Promise<void> {
    const target = await resolveTarget(page, this.drop);
    // Sortable controls can use the first move to start dragging and later moves to pick the target.
    await source.dragTo(target, { timeout, steps: 5, signal });
  }
}

class Scroll extends BrowserAction {
  readonly target: Target | null;
  readonly direction: string;

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    this.target = readTarget(data);
    this.direction = optionalString(data.direction, "direction")?.trim().toLowerCase() || "down";
    if (this.direction !== "up" && this.direction !== "down") throw new Error("direction must be up or down");
  }

  async execute({ page, timeout, signal }: ActionContext): Promise<void> {
    if (this.target) {
      const target = await resolveTarget(page, this.target);
      await target.scrollIntoViewIfNeeded({ timeout, signal });
      return;
    }
    // Leave the last line visible so the model does not skip unseen text.
    await page.evaluate((up: boolean) => {
      window.scrollBy(0, (up ? -1 : 1) * window.innerHeight * 0.9);
    }, this.direction === "up");
  }
}

// Keyboard and forms

class TypeText extends TargetAction {
  readonly text: string;

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    this.text = optionalString(data.text, "text") ?? "";
    if (!this.text) throw new Error("needs non-empty text");
  }

  async executeTarget(target: Locator, { timeout, signal }: ActionContext): Promise<void> {
    await target.fill(this.text, { timeout, signal });
  }
}

class Press extends BrowserAction {
  readonly key: string;
  readonly target: Target | null;

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    this.target = readTarget(data);
    this.key = normalizeKey(requireString(data.key, "key"));
  }

  async execute({ page, timeout, signal }: ActionContext): Promise<void> {
    if (!this.target) return page.keyboard.press(this.key);
    const target = await resolveTarget(page, this.target);
    await target.press(this.key, { timeout, signal });
  }
}

class Select extends TargetAction {
  readonly value: string;

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    this.value = requireString(data.value, "value").trim();
  }

  async executeTarget(target: Locator, { timeout, signal }: ActionContext): Promise<void> {
    await target.selectOption(this.value, { timeout, signal });
  }
}

class Upload extends TargetAction {
  readonly files: string[];

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    const files = data.files;
    if (!Array.isArray(files) || !files.length || !files.every((file) => typeof file === "string" && path.isAbsolute(file) && !file.includes("\0"))) {
      throw new Error("files must be a non-empty array of absolute local paths");
    }
    this.files = files;
  }

  async executeTarget(target: Locator, { page, timeout, signal }: ActionContext): Promise<void> {
    for (const file of this.files) {
      if (!(await stat(file)).isFile()) throw new Error(`Expected a regular file: ${file}`);
    }
    const isInput = (element: Element) => element.matches('input[type="file"]');
    if (await target.evaluate(isInput, undefined, { timeout, signal })) {
      await target.setInputFiles(this.files, { timeout, signal });
      return;
    }

    const controller = new AbortController();
    try {
      const [chooser] = await Promise.all([
        page.waitForEvent("filechooser", { timeout, signal: AbortSignal.any([controller.signal, signal]) }),
        target.click({ timeout, signal }),
      ]);
      await chooser.setFiles(this.files, { timeout, signal });
    } finally {
      controller.abort();
    }
  }
}

class Dialog extends BrowserAction {
  readonly value: string;
  readonly text: string;

  constructor(action: BrowserActionName, data: Fields) {
    super(action, data);
    this.value = requireString(data.value, "value").trim().toLowerCase();
    if (this.value !== "accept" && this.value !== "dismiss") throw new Error("value must be accept or dismiss");
    this.text = optionalString(data.text, "text") ?? "";
  }

  async execute({ answerDialog }: ActionContext): Promise<void> {
    await answerDialog(this.value === "accept", this.text);
  }
}

// One registry for parsing and dispatch. No session or page is needed to validate a batch.
const ACTIONS = {
  elements: Elements, markdown: Markdown, screenshot: Screenshot,
  open: Open, back: Back, forward: Forward, reload: Reload,
  click: Click, hover: Hover, hold: Hold, drag: Drag, scroll: Scroll,
  type: TypeText, press: Press, select: Select, upload: Upload, dialog: Dialog,
};
export const BROWSER_ACTIONS = Object.keys(ACTIONS) as BrowserActionName[];

export function readActions(value: unknown): BrowserAction[] {
  if (!Array.isArray(value) || value.length === 0) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "actions must be a non-empty array");
  }
  return value.map((data: unknown, index) => {
    const step = `Step ${index + 1}`;
    if (!data || typeof data !== "object" || Array.isArray(data)) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `${step} must be an object`);
    }
    const fields = data as Fields;
    const name = typeof fields.action === "string" ? fields.action.trim() : "";
    if (!isOneOf(name, BROWSER_ACTIONS)) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_ACTION", `${step} action must be one of: ${BROWSER_ACTIONS.join(", ")}`);
    }
    try {
      const action = new ACTIONS[name](name, fields);
      action.validateContext(index === value.length - 1);
      return action;
    } catch (error) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `${step} (${name}): ${errorMessage(error)}`);
    }
  });
}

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

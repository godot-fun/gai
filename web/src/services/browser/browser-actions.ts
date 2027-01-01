import { stat } from "node:fs/promises";
import path from "node:path";
import type { Locator, Page } from "playwright-core";
import { HttpError, HttpStatus, optionalString, requireString, type JsonObject } from "../../http";
import { errorMessage, isOneOf, parseHttpUrl, raceTimeout } from "../../utils";
import { PASSWORD_MASK } from "./aria";
import { browserService, navigatePage, PAGE_SETTLE_TIMEOUT_MS } from "./browser-service";
import { readTarget, resolveTarget, targetName, type Target } from "./browser-target";
import type { ActionContext } from "./browser-types";
import { takeSnapshot } from "./snapshot";

type BrowserActionName = keyof typeof ACTIONS;

/** Constructors parse their own fields before the session is acquired. Only execute touches the live page. */
export abstract class BrowserAction {
  constructor(readonly action: BrowserActionName) {}

  toString(): string {
    return this.action;
  }

  protected format(label: string, input?: string): string {
    const text = label.replace(/\s+/g, " ").trim();
    const args = [text, input].filter(Boolean).join(", ");
    return args ? `${this.action}(${args})` : this.action;
  }

  abstract execute(context: ActionContext): Promise<void>;
}

// Observations

class Elements extends BrowserAction {
  async execute({ page, result, timeout, signal }: ActionContext): Promise<void> {
    result.snapshot = await takeSnapshot(page, Math.min(timeout, PAGE_SETTLE_TIMEOUT_MS), signal);
    result.observation = "elements";
  }
}

class Markdown extends BrowserAction {
  async execute({ page, result, timeout, signal }: ActionContext): Promise<void> {
    const markdown = await raceTimeout(browserService.extractPageMarkdown(page), timeout, signal);
    if (!markdown) throw new Error("timed out reading the page");
    result.markdown = markdown.content;
    result.observation = "markdown";
  }
}

class Screenshot extends BrowserAction {
  async execute({ result, capture }: ActionContext): Promise<void> {
    await capture();
    if (!result.screenshotPath) throw new Error(result.screenshotError || "missing screenshotPath");
    result.observation = "screenshot";
  }
}

// Navigation

class Open extends BrowserAction {
  readonly url: URL;

  constructor(action: BrowserActionName, data: JsonObject) {
    super(action);
    const raw = requireString(data.url, "url").trim();
    const url = parseHttpUrl(raw);
    if (url === null || !/^https?:\/\//i.test(raw)) throw new Error("url must be an absolute HTTP or HTTPS URL");
    this.url = url;
  }

  override toString(): string {
    return this.format(this.url.hostname);
  }

  async execute({ page, timeout, signal }: ActionContext): Promise<void> {
    await navigatePage(page, this.url.href, timeout, signal);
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

abstract class TargetAction extends BrowserAction {
  readonly target: Target;

  constructor(action: BrowserActionName, data: JsonObject) {
    super(action);
    const target = readTarget(data);
    if (!target) throw new Error("needs a ref from elements or a selector");
    this.target = target;
  }

  override toString(): string {
    return this.format(targetName(this.target));
  }

  async execute(context: ActionContext): Promise<void> {
    const target = await resolveTarget(context, this.target, this.action);
    return this.executeTarget(target, context);
  }

  abstract executeTarget(target: Locator, context: ActionContext): Promise<void>;
}

// Mouse

// Firefox can create a new window well after click() resolves. Keep the full grace for
// explicit window targets and scripted opens, and a shorter grace for ordinary controls.
const POPUP_EVENT_WAIT_MS = 1_500;
const CLICK_SETTLE_MS = 300;

class Click extends TargetAction {
  async executeTarget(target: Locator, { page, timeout, adoptPopup, signal, dialogSignal }: ActionContext): Promise<void> {
    // A late selector may have missed the optional inspection. Allow the full popup window then.
    const popupExpected = this.target.info?.popupExpected ?? true;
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

  constructor(action: BrowserActionName, data: JsonObject) {
    super(action, data);
    const drop = readTarget(data, true);
    if (!drop) throw new Error("needs a drop target (toRef or toSelector)");
    this.drop = drop;
  }

  override toString(): string {
    const from = targetName(this.target);
    const to = targetName(this.drop);
    return from || to ? this.format(`${from || "?"}, ${to || "?"}`) : this.action;
  }

  async executeTarget(source: Locator, context: ActionContext): Promise<void> {
    const { timeout, signal } = context;
    const target = await resolveTarget(context, this.drop, this.action);
    // Sortable controls can use the first move to start dragging and later moves to pick the target.
    await source.dragTo(target, { timeout, steps: 5, signal });
  }
}

class Scroll extends BrowserAction {
  readonly target: Target | null;
  readonly direction: string;

  constructor(action: BrowserActionName, data: JsonObject) {
    super(action);
    this.target = readTarget(data);
    this.direction = optionalString(data.direction, "direction")?.trim().toLowerCase() || "down";
    if (this.direction !== "up" && this.direction !== "down") throw new Error("direction must be up or down");
  }

  override toString(): string {
    return this.format(this.target ? targetName(this.target) : this.direction);
  }

  async execute(context: ActionContext): Promise<void> {
    const { page, timeout, signal } = context;
    if (this.target) {
      const target = await resolveTarget(context, this.target, this.action);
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

  constructor(action: BrowserActionName, data: JsonObject) {
    super(action, data);
    this.text = optionalString(data.text, "text") ?? "";
    if (!this.text) throw new Error("needs non-empty text");
  }

  override toString(): string {
    // Omit input if the field could not be checked. Match ComputerTool's line escapes otherwise.
    if (!this.target.info) return super.toString();
    const input = this.target.info.sensitive ? PASSWORD_MASK : this.text.replaceAll("\r", "\\r").replaceAll("\n", "\\n");
    return this.format(targetName(this.target), input);
  }

  async executeTarget(target: Locator, { timeout, signal }: ActionContext): Promise<void> {
    await target.fill(this.text, { timeout, signal });
  }
}

class Press extends BrowserAction {
  readonly key: string;
  readonly target: Target | null;

  constructor(action: BrowserActionName, data: JsonObject) {
    super(action);
    this.target = readTarget(data);
    this.key = normalizeKey(requireString(data.key, "key"));
  }

  override toString(): string {
    return this.format(this.key);
  }

  async execute(context: ActionContext): Promise<void> {
    const { page, timeout, signal } = context;
    if (!this.target) return page.keyboard.press(this.key);
    const target = await resolveTarget(context, this.target, this.action);
    await target.press(this.key, { timeout, signal });
  }
}

class Select extends TargetAction {
  readonly value: string;

  constructor(action: BrowserActionName, data: JsonObject) {
    super(action, data);
    this.value = requireString(data.value, "value").trim();
  }

  async executeTarget(target: Locator, { timeout, signal }: ActionContext): Promise<void> {
    await target.selectOption(this.value, { timeout, signal });
  }
}

class Upload extends TargetAction {
  readonly files: string[];

  constructor(action: BrowserActionName, data: JsonObject) {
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

  constructor(action: BrowserActionName, data: JsonObject) {
    super(action);
    this.value = requireString(data.value, "value").trim().toLowerCase();
    if (this.value !== "accept" && this.value !== "dismiss") throw new Error("value must be accept or dismiss");
    this.text = optionalString(data.text, "text") ?? "";
  }

  override toString(): string {
    return this.format(this.value);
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
    const fields = data as JsonObject;
    const name = typeof fields.action === "string" ? fields.action.trim() : "";
    if (!isOneOf(name, BROWSER_ACTIONS)) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_ACTION", `${step} action must be one of: ${BROWSER_ACTIONS.join(", ")}`);
    }
    try {
      const observation = name === "elements" || name === "markdown" || name === "screenshot";
      if (observation && index !== value.length - 1) throw new Error(`${name} must be last`);
      const Action = ACTIONS[name];
      return new Action(name, fields);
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
  const keys: string[] = [];
  for (const part of raw.split("+")) {
    const key = part.trim();
    if (key) keys.push(KEY_ALIASES[key.toLowerCase()] ?? key);
  }
  if (keys.length === 0) return raw.trim();

  // Function keys are spelled F5, not f5.
  const last = keys.length - 1;
  if (/^f\d{1,2}$/i.test(keys[last])) keys[last] = keys[last].toUpperCase();
  return keys.join("+");
}

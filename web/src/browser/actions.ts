import { stat } from "node:fs/promises";
import path from "node:path";
import type { Locator, Page } from "playwright-core";
import { HttpError, HttpStatus, optionalString, requireString, type JsonObject } from "../http";
import { errorMessage, parseHttpUrl, raceTimeout } from "../utils";
import { browserService, navigatePage, PAGE_SETTLE_TIMEOUT_MS } from "./service";
import { readTarget, resolveTarget, targetName, type Target } from "./target";
import type { ActionContext } from "./types";
import { PASSWORD_MASK, takeSnapshot } from "./snapshot";

export const BROWSER_ACTIONS = [
  "elements", "markdown", "screenshot", "open", "back", "forward", "reload",
  "click", "hover", "hold", "drag", "scroll", "type", "press", "select", "upload", "dialog",
];

type Observation = "elements" | "markdown" | "screenshot";

type ElementAction =
  | { action: "click" | "hover" | "hold"; target: Target }
  | { action: "drag"; target: Target; drop: Target }
  | { action: "scroll"; target: Target | null; direction: "up" | "down" }
  | { action: "type"; target: Target; text: string }
  | { action: "press"; target: Target | null; key: string }
  | { action: "select"; target: Target; value: string }
  | { action: "upload"; target: Target; files: string[] };

export type BrowserAction =
  | { action: Observation | "back" | "forward" | "reload" }
  | { action: "open"; url: URL }
  | { action: "dialog"; value: "accept" | "dismiss"; text: string }
  | ElementAction;

/** Validate the entire batch before any step can change the page. */
export function readActions(value: unknown): BrowserAction[] {
  if (!Array.isArray(value) || value.length === 0) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "actions must be a non-empty array");
  }

  const steps: BrowserAction[] = [];
  for (let i = 0; i < value.length; i++) {
    const data = value[i];
    const step = `Step ${i + 1}`;
    if (!data || typeof data !== "object" || Array.isArray(data)) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `${step} must be an object`);
    }

    const name = typeof data.action === "string" ? data.action.trim() : "";
    let action: BrowserAction | undefined;
    try {
      action = readAction(name, data, i === value.length - 1);
    } catch (error) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `${step} (${name}): ${errorMessage(error)}`);
    }
    if (!action) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_ACTION", `${step} action must be one of: ${BROWSER_ACTIONS.join(", ")}`);
    }
    steps.push(action);
  }
  return steps;
}

function requireTarget(data: JsonObject): Target {
  const target = readTarget(data);
  if (!target) throw new Error("needs a ref from elements or a selector");
  return target;
}

function readAction(action: string, data: JsonObject, last: boolean): BrowserAction | undefined {
  switch (action) {
    case "elements":
    case "markdown":
    case "screenshot":
      if (!last) throw new Error(`${action} must be last`);
      return { action };
    case "back":
    case "forward":
    case "reload":
      return { action };
    case "open": {
      const raw = requireString(data.url, "url").trim();
      const url = parseHttpUrl(raw);
      if (!url || !/^https?:\/\//i.test(raw)) throw new Error("url must be an absolute HTTP or HTTPS URL");
      return { action, url };
    }
    case "press": {
      const target = readTarget(data);
      const key = requireString(data.key, "key");
      return { action, target, key: normalizeKey(key) };
    }
    case "scroll": {
      const target = readTarget(data);
      const direction = optionalString(data.direction, "direction")?.trim().toLowerCase() || "down";
      if (direction !== "up" && direction !== "down") throw new Error("direction must be up or down");
      return { action, target, direction };
    }
    case "dialog": {
      const value = requireString(data.value, "value").trim().toLowerCase();
      if (value !== "accept" && value !== "dismiss") throw new Error("value must be accept or dismiss");
      return { action, value, text: optionalString(data.text, "text") ?? "" };
    }
    case "click":
    case "hover":
    case "hold":
      return { action, target: requireTarget(data) };
    case "drag": {
      const target = requireTarget(data);
      const drop = readTarget(data, true);
      if (!drop) throw new Error("needs a drop target (toRef or toSelector)");
      return { action, target, drop };
    }
    case "type": {
      const target = requireTarget(data);
      const text = optionalString(data.text, "text");
      if (!text) throw new Error("needs non-empty text");
      return { action, target, text };
    }
    case "select":
      return { action, target: requireTarget(data), value: requireString(data.value, "value").trim() };
    case "upload":
      return { action, target: requireTarget(data), files: readFiles(data.files) };
  }
}

function readFiles(files: unknown): string[] {
  const message = "files must be a non-empty array of absolute local paths";
  if (!Array.isArray(files) || !files.length) throw new Error(message);
  for (const file of files) {
    if (typeof file !== "string" || !path.isAbsolute(file) || file.includes("\0")) throw new Error(message);
  }
  return files;
}

/** Never include selectors, file paths, URL credentials or unchecked form values. */
export function describeAction(step: BrowserAction): string {
  const args: string[] = [];
  const label = actionLabel(step).replace(/\s+/g, " ").trim();
  if (label) args.push(label);

  if (step.action === "type" && step.target.info) {
    if (step.target.info.sensitive) args.push(PASSWORD_MASK);
    else args.push(step.text.replaceAll("\r", "\\r").replaceAll("\n", "\\n"));
  }
  if (!args.length) return step.action;
  return `${step.action}(${args.join(", ")})`;
}

function actionLabel(step: BrowserAction): string {
  switch (step.action) {
    case "open":
      return step.url.hostname;
    case "press":
      return step.key;
    case "dialog":
      return step.value;
    case "scroll":
      return step.target ? targetName(step.target) : step.direction;
    case "drag": {
      const from = targetName(step.target);
      const to = targetName(step.drop);
      if (!from && !to) return "";
      return `${from || "?"}, ${to || "?"}`;
    }
    default:
      if ("target" in step) return targetName(step.target);
      return "";
  }
}

/** Only this phase touches a live page. */
export async function executeAction(step: BrowserAction, context: ActionContext): Promise<void> {
  const { page, timeout, signal } = context;
  switch (step.action) {
    case "elements":
    case "markdown":
    case "screenshot":
      return observe(step.action, context);
    case "open":
      return navigatePage(page, step.url.href, timeout, signal);
    case "back":
      await page.goBack({ waitUntil: "domcontentloaded", timeout, signal });
      return;
    case "forward":
      await page.goForward({ waitUntil: "domcontentloaded", timeout, signal });
      return;
    case "reload":
      await page.reload({ waitUntil: "domcontentloaded", timeout, signal });
      return;
    case "dialog":
      return context.answerDialog(step.value === "accept", step.text);
    default:
      return interact(step, context);
  }
}

async function observe(action: Observation, context: ActionContext): Promise<void> {
  const { page, result, timeout, signal } = context;
  if (action === "elements") {
    result.snapshot = await takeSnapshot(page, Math.min(timeout, PAGE_SETTLE_TIMEOUT_MS), signal);
  } else if (action === "markdown") {
    const markdown = await raceTimeout(browserService.extractPageMarkdown(page), timeout, signal);
    if (!markdown) throw new Error("timed out reading the page");
    result.markdown = markdown.content;
  } else {
    await context.capture();
    if (!result.screenshotPath) throw new Error(result.screenshotError || "missing screenshotPath");
  }
  result.observation = action;
}

async function interact(step: ElementAction, context: ActionContext): Promise<void> {
  const { page, timeout, signal } = context;
  // Only press and scroll can apply to the whole page.
  if (!step.target) {
    if (step.action === "press") return page.keyboard.press(step.key);
    if (step.action !== "scroll") throw new Error("missing target");
    const distance = step.direction === "up" ? -0.9 : 0.9;
    return page.evaluate(fraction => window.scrollBy(0, fraction * window.innerHeight), distance);
  }

  const options = { timeout, signal };
  const target = await resolveTarget(context, step.target, step.action);
  switch (step.action) {
    case "press":
      return target.press(step.key, options);
    case "scroll":
      return target.scrollIntoViewIfNeeded(options);
    case "click":
      return click(target, step.target.info?.popupExpected ?? true, context);
    case "hover":
      return target.hover(options);
    case "hold":
      return target.click({ delay: 1_000, ...options });
    case "drag": {
      const drop = await resolveTarget(context, step.drop, step.action);
      // Sortable controls may need multiple pointer moves to detect a drop.
      return target.dragTo(drop, { steps: 5, ...options });
    }
    case "type":
      return target.fill(step.text, options);
    case "select":
      await target.selectOption(step.value, options);
      return;
    case "upload":
      return uploadFiles(target, step.files, context);
  }
}

// Firefox can create a new window well after click() resolves. Keep the full grace for
// explicit window targets and scripted opens, and a shorter grace for ordinary controls.
const POPUP_EVENT_WAIT_MS = 1_500;
const CLICK_SETTLE_MS = 300;

async function click(target: Locator, popupExpected: boolean, context: ActionContext): Promise<void> {
  const { page, timeout, signal, dialogSignal } = context;
  const destination = Promise.withResolvers<Page | undefined>();
  const onNavigation = (): void => destination.resolve(undefined);
  let popup: Page | undefined;
  page.on("popup", destination.resolve);
  page.on("domcontentloaded", onNavigation);
  try {
    await target.click({ timeout, signal });
    const wait = popupExpected ? POPUP_EVENT_WAIT_MS : CLICK_SETTLE_MS;
    popup = await raceTimeout(destination.promise, wait, signal);
  } catch (error) {
    // Firefox can keep the click pending until its native dialog is answered.
    if (!dialogSignal.aborted) throw error;
  } finally {
    page.off("popup", destination.resolve);
    page.off("domcontentloaded", onNavigation);
  }
  if (popup && !popup.isClosed()) await context.adoptPopup(popup);
}

async function uploadFiles(target: Locator, files: string[], context: ActionContext): Promise<void> {
  const { page, timeout, signal } = context;
  for (const file of files) {
    const details = await stat(file);
    if (!details.isFile()) throw new Error(`Expected a regular file: ${file}`);
  }
  const isInput = (element: Element) => element.matches('input[type="file"]');
  if (await target.evaluate(isInput, undefined, { timeout, signal })) {
    await target.setInputFiles(files, { timeout, signal });
    return;
  }

  const controller = new AbortController();
  try {
    const chooserSignal = AbortSignal.any([controller.signal, signal]);
    const waiting = page.waitForEvent("filechooser", { timeout, signal: chooserSignal });
    const [chooser] = await Promise.all([waiting, target.click({ timeout, signal })]);
    await chooser.setFiles(files, { timeout, signal });
  } finally {
    controller.abort();
  }
}

/** Maps common key names to Playwright names. */
const KEY_ALIASES: Record<string, string> = {
  ctrl: "Control", control: "Control",
  cmd: "Meta", command: "Meta", meta: "Meta", super: "Meta", win: "Meta",
  alt: "Alt", option: "Alt", opt: "Alt",
  shift: "Shift",
  esc: "Escape", escape: "Escape",
  return: "Enter", enter: "Enter",
  tab: "Tab",
  space: "Space", spacebar: "Space",
  backspace: "Backspace",
  del: "Delete", delete: "Delete",
  ins: "Insert",
  left: "ArrowLeft", right: "ArrowRight",
  up: "ArrowUp", down: "ArrowDown",
  pageup: "PageUp", pagedown: "PageDown",
  home: "Home", end: "End",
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

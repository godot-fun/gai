import type { Locator } from "playwright-core";
import { optionalString, type JsonObject } from "../http";
import { trimOrEmpty } from "../utils";
import type { ActionContext } from "./types";

interface TargetInfo {
  name: string;
  sensitive: boolean;
  popupExpected: boolean;
}

export interface Target {
  ref: string;
  selector: string;
  info?: TargetInfo;
}

export function targetName(target: Target): string {
  return target.info?.name || target.ref;
}

export function readTarget(data: JsonObject, drop = false): Target | null {
  const refKey = drop ? "toRef" : "ref";
  const selectorKey = drop ? "toSelector" : "selector";
  const ref = trimOrEmpty(optionalString(data[refKey], refKey));
  const selector = trimOrEmpty(optionalString(data[selectorKey], selectorKey));
  return ref || selector ? { ref, selector } : null;
}

/** Resolve on the current page at execution time. A stale ref must never fall back to another element. */
export async function resolveTarget({ page, signal, timeout }: ActionContext, target: Target, action: string): Promise<Locator> {
  const { ref, selector } = target;
  const locator = page.locator(ref ? `aria-ref=${ref}` : selector).first();
  // Playwright waits for a selector to appear. A snapshot ref is tied to the original node.
  if (ref) {
    const count = await locator.count().catch(() => 0);
    if (count === 0) {
      throw new Error(`ref ${ref} is stale: the page changed since the last snapshot, use elements to refresh refs`);
    }
  }
  if (action === "press") return locator;

  // A newly opened page may still be rendering the field needed for the privacy check.
  const wait = Math.min(timeout, action === "type" ? 1_500 : 300);
  try {
    target.info = await locator.evaluate(describeTarget, action === "click", { timeout: wait, signal });
  } catch {
    target.info = undefined;
  }
  return locator;
}

/** Read the label before a click navigates or a fill changes the page. Never read editable values. */
function describeTarget(element: Element, click: boolean): TargetInfo {
  // Playwright runs this function in the page, so its helpers must stay inside it.
  function expectsPopup(): boolean {
    if (!click) return false;
    if (document.scripts.length > 0) return true;
    let target = element.closest("[formtarget]")?.getAttribute("formtarget");
    if (target == null) target = element.closest("a[target],area[target],form[target]")?.getAttribute("target");
    if (target == null) target = document.querySelector("base[target]")?.getAttribute("target");
    if (target && !/^_(self|parent|top)$/i.test(target)) return true;
    const handler = element.closest("[onclick]")?.getAttribute("onclick") ?? "";
    return /\b(open|setTimeout|setInterval)\b/.test(handler);
  }

  const editable = 'input, textarea, select, [contenteditable], [role="textbox"], [role="searchbox"], [role="combobox"]';
  function text(node?: Node | null): string {
    if (node?.nodeType === Node.TEXT_NODE) return node.textContent ?? "";
    if (!(node instanceof HTMLElement) || node.closest(editable) || node.isContentEditable) return "";
    if (!node.querySelector(editable)) return node.innerText.trim();

    // A wrapping label can contain both a caption and a live field.
    if (!(node instanceof HTMLLabelElement)) return "";
    const parts: string[] = [];
    for (const child of node.childNodes) parts.push(text(child));
    return parts.join(" ").trim();
  }

  function readLabel(): string {
    const ids = element.getAttribute("aria-labelledby")?.trim();
    const root = element.getRootNode();
    if (ids && (root instanceof Document || root instanceof ShadowRoot)) {
      const labels: string[] = [];
      for (const id of ids.split(/\s+/)) labels.push(text(root.getElementById(id)));
      const label = labels.join(" ").trim();
      if (label) return label;
    }

    const ariaLabel = element.getAttribute("aria-label")?.trim();
    if (ariaLabel) return ariaLabel;
    if (element instanceof HTMLInputElement || element instanceof HTMLTextAreaElement || element instanceof HTMLSelectElement) {
      const label = text(element.labels?.[0]);
      if (label) return label;
    }

    for (const attribute of ["placeholder", "title", "alt"]) {
      const value = element.getAttribute(attribute)?.trim();
      if (value) return value;
    }
    // Only button inputs use the value attribute as their visible caption.
    if (element.matches('input[type="button"], input[type="submit"], input[type="reset"]')) {
      const caption = element.getAttribute("value")?.trim();
      if (caption) return caption;
    }
    return text(element);
  }

  // Playwright can redirect a fill on a label to its associated control.
  let control = element;
  if (!(element instanceof HTMLInputElement)) control = element.closest("label")?.control ?? element;
  const sensitive = control.matches('input[type="password"], [autocomplete~="current-password" i], [autocomplete~="new-password" i], [autocomplete~="one-time-code" i]');
  const name = readLabel().replace(/\s+/g, " ").slice(0, 80);
  return { name, sensitive, popupExpected: expectsPopup() };
}

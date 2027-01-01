import type { Locator } from "playwright-core";
import { optionalString, type JsonObject } from "../../http";
import { trimOrEmpty } from "../../utils";
import type { ActionContext } from "./browser-types";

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
  if (ref && (await locator.count().catch(() => 0)) === 0) {
    throw new Error(`ref ${ref} is stale: the page changed since the last snapshot, use elements to refresh refs`);
  }
  // Press displays only the key. Other actions use a best-effort label before the page changes.
  if (action !== "press") {
    // A newly opened page may still be rendering the field needed for the privacy check.
    const wait = Math.min(timeout, action === "type" ? 1_500 : 300);
    target.info = await locator.evaluate(describeTarget, action === "click", { timeout: wait, signal }).catch(() => undefined);
  }
  return locator;
}

/** Read the label before a click navigates or a fill changes the page. Never read editable values. */
function describeTarget(element: Element, click: boolean): TargetInfo {
  // Share the label lookup with the popup check. Delegated handlers may have no hint on the node.
  let popupExpected = click && document.scripts.length > 0;
  if (click && !popupExpected) {
    const target = element.closest("[formtarget]")?.getAttribute("formtarget")
      ?? element.closest("a[target],area[target],form[target]")?.getAttribute("target")
      ?? document.querySelector("base[target]")?.getAttribute("target");
    const handler = element.closest("[onclick]")?.getAttribute("onclick") ?? "";
    popupExpected = (!!target && !/^_(self|parent|top)$/i.test(target)) || /\b(open|setTimeout|setInterval)\b/.test(handler);
  }
  const editable = 'input, textarea, select, [contenteditable], [role="textbox"], [role="searchbox"], [role="combobox"]';
  const text = (node?: Node | null): string => {
    if (node?.nodeType === Node.TEXT_NODE) return node.textContent ?? "";
    if (!(node instanceof HTMLElement) || node.closest(editable) || node.isContentEditable) return "";
    if (node.querySelector(editable)) {
      // A wrapping label can contain both a caption and a live field.
      if (!(node instanceof HTMLLabelElement)) return "";
      return Array.from(node.childNodes, text).join(" ").trim();
    }
    return node.innerText.trim();
  };
  const root = element.getRootNode() as Document | ShadowRoot;
  const labelIds = element.getAttribute("aria-labelledby")?.trim();
  const labels: string[] = [];
  if (labelIds) {
    for (const id of labelIds.split(/\s+/)) labels.push(text(root.getElementById(id)));
  }
  const labelledBy = labels.join(" ").trim();
  const label = element instanceof HTMLInputElement || element instanceof HTMLTextAreaElement || element instanceof HTMLSelectElement
    ? element.labels?.[0] : null;
  // Only button inputs use the value attribute as their visible caption.
  const caption = element.matches('input[type="button"], input[type="submit"], input[type="reset"]')
    ? element.getAttribute("value")?.trim() : "";
  const name = labelledBy || element.getAttribute("aria-label")?.trim() || text(label)
    || element.getAttribute("placeholder")?.trim() || element.getAttribute("title")?.trim()
    || element.getAttribute("alt")?.trim() || caption || text(element);
  // Playwright can redirect a fill on a label to its associated control.
  const control = element instanceof HTMLInputElement ? element : element.closest("label")?.control ?? element;
  const sensitive = control.matches('input[type="password"], [autocomplete~="current-password" i], [autocomplete~="new-password" i], [autocomplete~="one-time-code" i]');
  return { name: name.replace(/\s+/g, " ").slice(0, 80), sensitive, popupExpected };
}

import { setTimeout as delay } from "node:timers/promises";
import type { Page } from "playwright-core";

/** Replacement for passwords in both snapshots and action summaries. */
export const PASSWORD_MASK = "••••";

const INDENT = "  ";

/** The roles an agent can act on; everything else is either structure or page prose. */
const INTERACTIVE = new Set([
  "link", "button", "textbox", "searchbox", "checkbox", "radio", "combobox",
  "listbox", "option", "menuitem", "menuitemcheckbox", "menuitemradio", "tab",
  "switch", "slider", "spinbutton", "summary", "treeitem",
]);

/** Structural nodes kept as context for the interactive children they hold. */
const CONTAINERS = new Set([
  "navigation", "main", "banner", "contentinfo", "complementary", "form", "dialog", "region",
  "search", "menu", "menubar", "tablist", "toolbar", "tree", "grid", "iframe",
]);

const SNAPSHOT_RETRY_DELAY_MS = 300;

/** Keeps a snapshot inside the budget the agent uses for other tool output. */
export const MAX_SNAPSHOT_CHARS = 24_000;
export const SNAPSHOT_TRUNCATED_SUFFIX = "\n... (snapshot truncated: use the markdown action, or open a narrower page)";

/** Stands in for a page that exposed no interactive element at all. */
export const EMPTY_PAGE_SNAPSHOT = "(page has no interactive elements; use the markdown action to read its text)";

/** Collects a snapshot, retrying once when the page is still loading. */
export async function takeSnapshot(page: Page, timeout: number, signal?: AbortSignal): Promise<string> {
  // A step that navigated may still be parsing; waiting here is what replaces a model-driven `wait`.
  await page.waitForLoadState("domcontentloaded", { timeout, signal }).catch(() => undefined);
  signal?.throwIfAborted();
  let text = await readAriaSnapshot(page, timeout, signal);
  if (!text.trim()) {
    await delay(SNAPSHOT_RETRY_DELAY_MS, undefined, { signal });
    text = await readAriaSnapshot(page, timeout, signal);
  }
  const { roots, fields } = parseSnapshot(text);
  const baseUrl = page.url();
  const passwords = await passwordRefs(page, fields, timeout, signal);
  signal?.throwIfAborted();
  const result = printSnapshot(roots, baseUrl, passwords);
  return result ? truncateSnapshot(result) : EMPTY_PAGE_SNAPSHOT;
}

/** A typed secret must never travel back to the model, whatever the field is labelled. */
async function passwordRefs(page: Page, refs: string[], timeout: number, signal?: AbortSignal): Promise<Set<string>> {
  const masked = new Set<string>();
  async function checkField(ref: string): Promise<void> {
    const field = page.locator(`aria-ref=${ref}`);
    try {
      const password = await field.evaluate(isPasswordInput, undefined, { timeout, signal });
      if (password) masked.add(ref);
    } catch {
      // A detached field could have contained a password.
      masked.add(ref);
    }
  }

  await Promise.all(refs.map(checkField));
  return masked;
}

function isPasswordInput(element: Element): boolean {
  return element instanceof HTMLInputElement && element.type === "password";
}

/**
 * Playwright's agent-facing aria snapshot of the whole document: it prunes the tree, inlines iframe
 * content and hands out `[ref=...]` handles that `aria-ref=` selectors resolve again.
 */
async function readAriaSnapshot(page: Page, timeout: number, signal?: AbortSignal): Promise<string> {
  try {
    return await page.locator("body").ariaSnapshot({ mode: "ai", timeout, signal });
  } catch (error) {
    signal?.throwIfAborted();
    // A document without a body (an XML or SVG response) has nothing to read.
    console.error("Browser aria snapshot failed", error);
    return "";
  }
}

interface AriaNode {
  role: string;
  /** The printed line without indentation, e.g. `- link "Alpha" [ref=e3] [cursor=pointer]:`. */
  line: string;
  /** `/url`, `/placeholder`, ... lines that belong to this node. */
  props: string[];
  /** Playwright flags a node whose computed cursor is pointer, whether or not its role says so. */
  clickable: boolean;
  children: AriaNode[];
  field?: { ref: string; maskedLine: string };
}

/** The name can contain escaped quotes, colons and text that looks like a flag. */
function readNode(line: string): AriaNode {
  const node: AriaNode = { role: "", line, props: [], clickable: false, children: [] };
  const match = /^- ([A-Za-z0-9_-]+)/.exec(line);
  if (!match) return node;
  node.role = match[1];

  let ref = "";
  let quoted = false;
  for (let i = match[0].length; i < line.length; i++) {
    const char = line[i];
    if (quoted) {
      if (char === "\\") i++;
      else if (char === '"') quoted = false;
      continue;
    }
    if (char === '"') {
      quoted = true;
      continue;
    }
    if (char === ":") {
      if (node.role === "textbox" && ref) {
        node.field = { ref, maskedLine: line.slice(0, i) + ": " + PASSWORD_MASK };
      }
      break;
    }
    if (char !== "[") continue;
    const end = line.indexOf("]", i);
    if (end < 0) break;
    const flag = line.slice(i + 1, end);
    if (flag === "cursor=pointer") node.clickable = true;
    if (flag.startsWith("ref=")) ref = flag.slice(4);
    i = end;
  }
  return node;
}

export function parseSnapshot(text: string) {
  const fields: string[] = [];
  const roots: AriaNode[] = [];
  const ancestors: { depth: number; node: AriaNode }[] = [];
  for (const raw of text.split("\n")) {
    const line = raw.trimStart();
    if (!line.startsWith("- ")) continue;
    const depth = raw.length - line.length;
    let parent = ancestors.at(-1);
    while (parent && parent.depth >= depth) {
      ancestors.pop();
      parent = ancestors.at(-1);
    }

    if (line.startsWith("- /")) {
      parent?.node.props.push(line);
      continue;
    }
    const node = readNode(line);
    if (node.field) fields.push(node.field.ref);
    if (parent) parent.node.children.push(node);
    else roots.push(node);
    ancestors.push({ depth, node });
  }
  return { roots, fields };
}

/** Skip plain wrappers and empty landmarks. Always mask before returning the text. */
export function printSnapshot(roots: AriaNode[], baseUrl: string, passwords: ReadonlySet<string>): string {
  const base = URL.parse(baseUrl);
  const lines: string[] = [];

  function collect(node: AriaNode, indent: string): void {
    const actionable = INTERACTIVE.has(node.role) || node.clickable;
    if (!actionable && !CONTAINERS.has(node.role)) {
      for (const child of node.children) collect(child, indent);
      return;
    }

    const start = lines.length;
    const childIndent = indent + INDENT;
    let line = node.line;
    if (node.field && passwords.has(node.field.ref)) line = node.field.maskedLine;
    lines.push(indent + line);
    for (const prop of node.props) lines.push(childIndent + shortenUrl(prop, base));

    const childStart = lines.length;
    for (const child of node.children) {
      // A clickable wrapper can get its only label from a bare text child.
      if (node.clickable && child.role === "text" && child.children.length === 0) {
        lines.push(childIndent + child.line);
      } else {
        collect(child, childIndent);
      }
    }
    // Drop an empty landmark together with its property lines.
    if (!actionable && lines.length === childStart) lines.length = start;
  }

  for (const root of roots) collect(root, "");
  return lines.join("\n");
}

/** Preserve the original quoting, relative paths and cross-origin URLs. */
function shortenUrl(prop: string, base: URL | null): string {
  const prefix = "- /url: ";
  if (!base || !prop.startsWith(prefix)) return prop;
  const raw = prop.slice(prefix.length).trim();
  const quoted = raw.startsWith('"');
  try {
    const url = URL.parse(quoted ? JSON.parse(raw) : raw);
    if (!url || url.origin !== base.origin) return prop;
    const short = url.pathname + url.search + url.hash;
    return prefix + (quoted ? JSON.stringify(short) : short);
  } catch {
    return prop;
  }
}

/** Cuts at a line boundary so a truncated snapshot never shows half a node, and reports that it was cut. */
export function truncateSnapshot(text: string): string {
  if (text.length <= MAX_SNAPSHOT_CHARS) return text;
  const limit = MAX_SNAPSHOT_CHARS - SNAPSHOT_TRUNCATED_SUFFIX.length;
  const cut = text.lastIndexOf("\n", limit);
  return text.slice(0, cut > 0 ? cut : limit) + SNAPSHOT_TRUNCATED_SUFFIX;
}

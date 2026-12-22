/**
 * The page as Playwright prints it.
 *
 * `locator.ariaSnapshot({ mode: "ai" })` runs inside the browser, builds the accessible tree, prunes
 * it for an agent, inlines iframe content and hands every node a `[ref=e12]` handle that the
 * `aria-ref=` selector resolves again. Its YAML is model-facing text as it is; two things are done
 * on top of it, both on the printed lines:
 *
 * - prose, headings and other static nodes are dropped, so a content page costs links and fields
 *   instead of its whole article ([function pruneSnapshot]); a node Playwright flags
 *   `[cursor=pointer]` survives even when its role is not interactive, because pages do wire
 *   clicks onto plain `div`/`p` elements (a modal footer "Close" is the usual one);
 * - the value Playwright prints for a password field is replaced by a mask
 *   ([function secretValueRefs], [function maskPasswords]).
 */

/** A typed secret is never echoed back, whatever the field is labelled. */
export const PASSWORD_MASK = "••••";

const INDENT = 2;

/** The roles an agent can act on; everything else is either structure or page prose. */
const INTERACTIVE = new Set([
  "link",
  "button",
  "textbox",
  "searchbox",
  "checkbox",
  "radio",
  "combobox",
  "listbox",
  "option",
  "menuitem",
  "menuitemcheckbox",
  "menuitemradio",
  "tab",
  "switch",
  "slider",
  "spinbutton",
  "summary",
  "treeitem",
]);

/** Structural nodes kept as context for the interactive children they hold. */
const CONTAINERS = new Set([
  "navigation",
  "main",
  "banner",
  "contentinfo",
  "complementary",
  "form",
  "dialog",
  "region",
  "search",
  "menu",
  "menubar",
  "tablist",
  "toolbar",
  "tree",
  "grid",
  "iframe",
]);

/** One node of the printed tree: its line, the property lines under it, and its children. */
interface AriaNode {
  role: string;
  /** The printed line without indentation, e.g. `- link "Alpha" [ref=e3] [cursor=pointer]:`. */
  line: string;
  /** `/url`, `/placeholder`, ... lines that belong to this node. */
  props: string[];
  /** Playwright flags a node whose computed cursor is pointer, whether or not its role says so. */
  clickable: boolean;
  children: AriaNode[];
}

/**
 * Keeps the interactive nodes and the landmarks that hold them, and prints them as the same YAML at
 * a normalized indentation. A node that is neither is dropped and its kept descendants move up.
 */
export function pruneSnapshot(text: string): string {
  const lines: string[] = [];
  for (const root of parseTree(text)) collect(root, 0, lines);
  return lines.join("\n");
}

/**
 * Prints a link target on the page's own origin as its path, the way Playwright's newer AI snapshots
 * do, so a long absolute URL costs no more than the route the model has to click. Anything on
 * another origin, and any unparsable value, is left as it was printed.
 */
export function shortenUrls(text: string, base: string): string {
  let origin = "";
  try {
    origin = new URL(base).origin;
  } catch {
    return text;
  }
  return text
    .split("\n")
    .map((line) => {
      const match = /^(\s*- \/url: )(.+)$/.exec(line);
      if (match === null) return line;
      const raw = match[2]!.trim();
      // Playwright quotes a value with JSON when YAML would need it; keep the quoting it chose.
      const quoted = raw.startsWith('"');
      const value = quoted ? parseQuoted(raw) : raw;
      if (value === null) return line;
      let url: URL;
      try {
        url = new URL(value);
      } catch {
        return line;
      }
      if (url.origin !== origin) return line;
      const short = `${url.pathname}${url.search}${url.hash}`;
      return `${match[1]}${quoted ? JSON.stringify(short) : short}`;
    })
    .join("\n");
}

/** Refs of the filled text fields: only a field with a value can be holding a secret. */
export function secretValueRefs(text: string): string[] {
  const refs: string[] = [];
  for (const line of text.split("\n")) {
    const key = readKey(line);
    if (key !== null && key.role === "textbox" && key.ref !== "" && key.colon >= 0) refs.push(key.ref);
  }
  return refs;
}

/** Prints `PASSWORD_MASK` in place of the value of the refs the page reported as password fields. */
export function maskPasswords(text: string, refs: ReadonlySet<string>): string {
  if (refs.size === 0) return text;
  return text
    .split("\n")
    .map((line) => {
      const key = readKey(line);
      if (key === null || key.role !== "textbox" || key.colon < 0 || !refs.has(key.ref)) return line;
      return `${line.slice(0, key.colon)}: ${PASSWORD_MASK}`;
    })
    .join("\n");
}

/** Splits the printed tree into nodes; `depth` is carried by indentation alone. */
function parseTree(text: string): AriaNode[] {
  const roots: AriaNode[] = [];
  const ancestors: { depth: number; node: AriaNode }[] = [];
  for (const raw of text.split("\n")) {
    const trimmed = raw.trimStart();
    if (!trimmed.startsWith("- ")) continue;
    // `- /url: /a` and `- /placeholder: ...` describe the node above them.
    if (trimmed.startsWith("- /")) {
      const parent = ancestors[ancestors.length - 1];
      if (parent !== undefined) parent.node.props.push(trimmed);
      continue;
    }
    const depth = Math.floor((raw.length - trimmed.length) / INDENT);
    // One tokenization feeds both the role and the cursor flag, so the two can never disagree.
    const key = readKey(trimmed);
    const node: AriaNode = {
      role: key?.role ?? "",
      line: trimmed,
      props: [],
      clickable: key?.flags.includes(CURSOR_POINTER_FLAG) ?? false,
      children: [],
    };
    while (ancestors.length > 0 && ancestors[ancestors.length - 1]!.depth >= depth) ancestors.pop();
    const parent = ancestors.at(-1);
    if (parent === undefined) roots.push(node);
    else parent.node.children.push(node);
    ancestors.push({ depth, node });
  }
  return roots;
}

/**
 * Writes the kept nodes of one subtree. `depth` is the indentation a kept node prints at; a dropped
 * node hands the same depth down to its children, so they take its place in the tree.
 */
function collect(node: AriaNode, depth: number, out: string[]): void {
  // A pointer cursor is how a page says "this is clickable" on elements whose role cannot, such as
  // a `div` with a click handler; keeping it costs one line and is the only handle the model gets.
  const actionable = INTERACTIVE.has(node.role) || node.clickable;
  const container = CONTAINERS.has(node.role);
  const childDepth = depth + (actionable || container ? 1 : 0);
  const children: string[] = [];
  for (const child of node.children) {
    // A clickable wrapper often carries its label as a bare text child (`<div onclick>Card with <a>
    // link</a></div>` prints as a nameless generic with `- text:` below it), so that text stays.
    if (node.clickable && child.role === TEXT_ROLE && child.children.length === 0)
      children.push(`${" ".repeat(childDepth * INDENT)}${child.line}`);
    else
      collect(child, childDepth, children);
  }
  if (actionable || container) {
    // A landmark with nothing to act on is a line without a purpose.
    if (!actionable && children.length === 0) return;
    out.push(`${" ".repeat(depth * INDENT)}${node.line}`);
    for (const prop of node.props) out.push(`${" ".repeat(childDepth * INDENT)}${prop}`);
    out.push(...children);
    return;
  }
  out.push(...children);
}

/** Playwright prints this flag on the outermost node whose computed `cursor` is `pointer`. */
const CURSOR_POINTER_FLAG = "cursor=pointer";

/** The role Playwright gives a bare text run inside a node. */
const TEXT_ROLE = "text";

/** Where a printed line keeps its key: everything left of `colon` is `- role "name" [flags]`. */
interface LineKey {
  role: string;
  ref: string;
  /** The `[...]` flags of the key, in printed order, e.g. `["active"]`, `["cursor=pointer"]`. */
  flags: string[];
  /** Index of the `:` that ends the key, or -1 when the line carries no value. */
  colon: number;
}

/**
 * Reads the key part of one printed line: role, ref, flags and where the value starts. Names are
 * JSON-quoted and flags live in `[...]`, so the line is tokenized rather than split.
 */
function readKey(line: string): LineKey | null {
  const body = line.trimStart();
  if (!body.startsWith("- ")) return null;
  const start = line.length - body.length + 2;
  const text = line.slice(start);
  const roleMatch = /^[A-Za-z0-9_-]+/.exec(text);
  // `- /url: /a` and `- /placeholder: ...` are properties, not nodes.
  if (roleMatch === null) return null;
  let ref = "";
  const flags: string[] = [];
  let cursor = roleMatch[0].length;
  while (cursor < text.length) {
    const char = text[cursor];
    if (char === " " || char === "\t") {
      cursor += 1;
      continue;
    }
    if (char === '"') {
      cursor = endOfQuoted(text, cursor) + 1;
      continue;
    }
    if (char === "[") {
      const close = text.indexOf("]", cursor);
      const flag = close < 0 ? text.slice(cursor + 1) : text.slice(cursor + 1, close);
      flags.push(flag);
      if (flag.startsWith("ref=")) ref = flag.slice(4);
      cursor = close < 0 ? text.length : close + 1;
      continue;
    }
    if (char === ":") return { role: roleMatch[0], ref, flags, colon: start + cursor };
    cursor += 1;
  }
  return { role: roleMatch[0], ref, flags, colon: -1 };
}

/** Reads a YAML scalar Playwright wrote: JSON-quoted, single-quoted, or plain. */
function parseQuoted(raw: string): string | null {
  if (raw.startsWith('"')) {
    try {
      return JSON.parse(raw) as string;
    } catch {
      return null;
    }
  }
  if (raw.startsWith("'") && raw.endsWith("'")) return raw.slice(1, -1).replace(/''/g, "'");
  return raw;
}

/** Finds the closing quote of a JSON string, skipping escaped ones. */
function endOfQuoted(text: string, start: number): number {
  for (let index = start + 1; index < text.length; index += 1) {
    const char = text[index];
    if (char === "\\") {
      index += 1;
      continue;
    }
    if (char === '"') return index;
  }
  return text.length - 1;
}

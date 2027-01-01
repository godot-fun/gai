/** Replacement for passwords in both snapshots and action summaries. */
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

/** Only shorten same-origin links. Preserve Playwright's JSON quoting in the snapshot. */
export function shortenUrls(text: string, base: string): string {
  const page = URL.parse(base);
  if (!page) return text;

  const lines = text.split("\n");
  for (const [index, line] of lines.entries()) {
    const match = /^(\s*- \/url: )(.+)$/.exec(line);
    if (!match) continue;
    const raw = match[2].trim();
    const quoted = raw.startsWith('"');
    let url: URL | null;
    try {
      url = URL.parse(quoted ? JSON.parse(raw) : raw);
    } catch {
      continue;
    }
    if (!url || url.origin !== page.origin) continue;
    const short = url.pathname + url.search + url.hash;
    lines[index] = match[1] + (quoted ? JSON.stringify(short) : short);
  }
  return lines.join("\n");
}

/** Only textboxes with a ref and a value can contain a secret we need to mask. */
function filledTextbox(line: string): LineKey | null {
  if (!line.trimStart().startsWith("- textbox")) return null;
  const key = readKey(line);
  if (!key || key.role !== "textbox" || !key.ref || key.colon < 0) return null;
  return key;
}

export function secretValueRefs(text: string): string[] {
  const refs: string[] = [];
  for (const line of text.split("\n")) {
    const field = filledTextbox(line);
    if (field) refs.push(field.ref);
  }
  return refs;
}

export function maskPasswords(text: string, refs: ReadonlySet<string>): string {
  if (refs.size === 0) return text;
  const lines = text.split("\n");
  for (const [index, line] of lines.entries()) {
    const field = filledTextbox(line);
    if (field && refs.has(field.ref)) lines[index] = line.slice(0, field.colon) + ": " + PASSWORD_MASK;
  }
  return lines.join("\n");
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
      ancestors.at(-1)?.node.props.push(trimmed);
      continue;
    }
    const depth = Math.floor((raw.length - trimmed.length) / INDENT);
    // One tokenization feeds both the role and the cursor flag, so the two can never disagree.
    const key = readKey(trimmed);
    const node: AriaNode = {
      role: key?.role ?? "",
      line: trimmed,
      props: [],
      clickable: key?.clickable ?? false,
      children: [],
    };
    while (ancestors.length > 0 && ancestors[ancestors.length - 1].depth >= depth) ancestors.pop();
    const parent = ancestors.at(-1);
    if (parent === undefined) roots.push(node);
    else parent.node.children.push(node);
    ancestors.push({ depth, node });
  }
  return roots;
}

/** Write directly into the output. Plain wrappers pass their indentation to their children. */
function collect(node: AriaNode, depth: number, lines: string[]): void {
  const actionable = INTERACTIVE.has(node.role) || node.clickable;
  if (!actionable && !CONTAINERS.has(node.role)) {
    for (const child of node.children) collect(child, depth, lines);
    return;
  }

  const start = lines.length;
  const childIndent = " ".repeat((depth + 1) * INDENT);
  lines.push(" ".repeat(depth * INDENT) + node.line);
  for (const prop of node.props) lines.push(childIndent + prop);

  const childStart = lines.length;
  for (const child of node.children) {
    // A clickable wrapper can get its only label from a bare text child.
    if (node.clickable && child.role === "text" && child.children.length === 0) {
      lines.push(childIndent + child.line);
    } else {
      collect(child, depth + 1, lines);
    }
  }
  // Drop an empty landmark together with its property lines.
  if (!actionable && lines.length === childStart) lines.length = start;
}

/** Where a printed line keeps its key: everything left of `colon` is `- role "name" [flags]`. */
interface LineKey {
  role: string;
  ref: string;
  clickable: boolean;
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
  let clickable = false;
  let cursor = roleMatch[0].length;
  while (cursor < text.length) {
    const char = text[cursor];
    if (char === '"') {
      cursor = endOfQuoted(text, cursor) + 1;
      continue;
    }
    if (char === "[") {
      const close = text.indexOf("]", cursor);
      const flag = close < 0 ? text.slice(cursor + 1) : text.slice(cursor + 1, close);
      if (flag === "cursor=pointer") clickable = true;
      if (flag.startsWith("ref=")) ref = flag.slice(4);
      cursor = close < 0 ? text.length : close + 1;
      continue;
    }
    if (char === ":") return { role: roleMatch[0], ref, clickable, colon: start + cursor };
    cursor += 1;
  }
  return { role: roleMatch[0], ref, clickable, colon: -1 };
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

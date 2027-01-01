import assert from "node:assert/strict";
import { test } from "node:test";
import {
  MAX_SNAPSHOT_CHARS, PASSWORD_MASK, SNAPSHOT_TRUNCATED_SUFFIX,
  parseSnapshot, printSnapshot, truncateSnapshot,
} from "../src/browser/snapshot";

function render(text: string, passwords: string[] = [], baseUrl = ""): string {
  const { roots } = parseSnapshot(text);
  return printSnapshot(roots, baseUrl, new Set(passwords));
}

/** The printed form of `locator.ariaSnapshot({ mode: "ai" })`, as Playwright 1.62 emits it. */
const SAMPLE = [
  "- generic [active] [ref=e1]:",
  '  - navigation "Main" [ref=e2]:',
  '    - link "Alpha" [ref=e3] [cursor=pointer]:',
  "      - /url: /a",
  "  - main [ref=e4]:",
  "    - generic [ref=e5]:",
  "      - text: Query",
  '      - textbox "Query" [ref=e6]: typed text',
  "      - textbox [ref=e7]: secret",
  "    - iframe [ref=e8]:",
  '      - button "Inside frame" [ref=f1e2]',
  '    - heading "Title" [level=1] [ref=e9]',
  "    - paragraph [ref=e10]: Some prose paragraph here.",
].join("\n");

test("parseSnapshot finds the filled text fields only", () => {
  assert.deepEqual(parseSnapshot(SAMPLE).fields, ["e6", "e7"]);
  // A field without a value, another role, and a property line carry no secret.
  assert.deepEqual(parseSnapshot(["- main [ref=e1]:", '  - textbox "Empty" [ref=e2]', '  - combobox "Sort" [ref=e3]: asc', "  - /url: /a"].join("\n")).fields, []);
});

test("printSnapshot blanks the value of a password field and nothing else", () => {
  const masked = render(SAMPLE, ["e7"]);
  assert.ok(masked.includes(`  - textbox [ref=e7]: ${PASSWORD_MASK}`));
  assert.ok(masked.includes('  - textbox "Query" [ref=e6]: typed text'));
  assert.ok(!masked.includes("secret"));
  // Every other line, indentation and order included, stays byte for byte.
  const before = render(SAMPLE).split("\n").filter((line) => !line.includes("[ref=e7]"));
  const after = masked.split("\n").filter((line) => !line.includes("[ref=e7]"));
  assert.deepEqual(after, before);
});

test("printSnapshot leaves a snapshot alone when nothing is masked", () => {
  const plain = render(SAMPLE);
  assert.ok(plain.includes("textbox [ref=e7]: secret"));
  assert.equal(render(SAMPLE, ["e9"]), plain);
});

test("a quoted name never hides the value boundary", () => {
  const text = ['- main [ref=e1]:', '  - textbox "Search: [ref=e9] site" [ref=e3]: typed'].join("\n");
  assert.deepEqual(parseSnapshot(text).fields, ["e3"]);
  assert.ok(render(text, ["e3"]).includes(`  - textbox "Search: [ref=e9] site" [ref=e3]: ${PASSWORD_MASK}`));
});

test("escaped quotes in a name cannot expose a field value or add a clickable flag", () => {
  const key = '- textbox "Say \\"hi\\": [ref=fake]" [ref=e1]';
  const text = key + ': secret\n- paragraph "Say \\"hi\\" [cursor=pointer]": prose';
  assert.deepEqual(parseSnapshot(text).fields, ["e1"]);
  assert.equal(render(text, ["e1"]), key + ": " + PASSWORD_MASK);
});

test("a property after a child belongs to the parent at its indentation level", () => {
  const text = "- link [ref=e1]:\n  - text: Label\n  - /url: /docs";
  assert.equal(render(text), "- link [ref=e1]:\n  - /url: /docs");
});

test("a quoted value is replaced whole, so no fragment of it survives", () => {
  const text = ['- main [ref=e1]:', '  - textbox "Query" [ref=e2]: "a: b\\"c"'].join("\n");
  const masked = render(text, ["e2"]);
  assert.equal(masked, ['- main [ref=e1]:', `  - textbox "Query" [ref=e2]: ${PASSWORD_MASK}`].join("\n"));
});

test("printSnapshot keeps interactive nodes and the landmarks holding them", () => {
  assert.equal(
    render(SAMPLE),
    [
      '- navigation "Main" [ref=e2]:',
      '  - link "Alpha" [ref=e3] [cursor=pointer]:',
      "    - /url: /a",
      "- main [ref=e4]:",
      '  - textbox "Query" [ref=e6]: typed text',
      "  - textbox [ref=e7]: secret",
      "  - iframe [ref=e8]:",
      '    - button "Inside frame" [ref=f1e2]',
    ].join("\n"),
  );
});

test("printSnapshot drops a landmark that holds nothing to act on", () => {
  const text = [
    "- main [ref=e1]:",
    '  - heading "Article" [level=1] [ref=e2]',
    '  - paragraph [ref=e3]: Only prose here.',
    "- contentinfo [ref=e4]:",
    '  - paragraph [ref=e5]: Footer prose.',
  ].join("\n");
  assert.equal(render(text), "");
});

test("printSnapshot unwraps plain containers and keeps landmarks inside them", () => {
  const text = [
    "- generic [ref=e1]:",
    "  - generic [ref=e2]:",
    '    - navigation "Breadcrumb" [ref=e3]:',
    '      - link "Home" [ref=f1e4]',
    "- generic [ref=e5]:",
    '  - menu [ref=e6]:',
    '    - menuitem "Copy" [ref=e7]',
  ].join("\n");
  assert.equal(
    render(text),
    [
      '- navigation "Breadcrumb" [ref=e3]:',
      '  - link "Home" [ref=f1e4]',
      "- menu [ref=e6]:",
      '  - menuitem "Copy" [ref=e7]',
    ].join("\n"),
  );
});

test("printSnapshot keeps a clickable node whose role is not interactive", () => {
  // the-internet's entry_ad modal: the "Close" is a <p> with a click handler, so only Playwright's
  // cursor flag says it can be clicked.
  const text = [
    "- main [ref=e1]:",
    '  - heading "Entry Ad" [level=3] [ref=e2]',
    "  - paragraph [ref=e3]: Displays an ad on page load.",
    '  - link "click here" [ref=e4] [cursor=pointer]:',
    '    - /url: ""',
    "  - generic [ref=e5]:",
    '    - heading "This is a modal window" [level=3] [ref=e6]',
    '    - paragraph [ref=e7]: "It\'s commonly used to encourage a user to take an action."',
    "    - paragraph [ref=e8] [cursor=pointer]: Close",
  ].join("\n");
  assert.equal(
    render(text),
    ["- main [ref=e1]:", '  - link "click here" [ref=e4] [cursor=pointer]:', '    - /url: ""', "  - paragraph [ref=e8] [cursor=pointer]: Close"].join("\n"),
  );
});

test("printSnapshot keeps a pointer-cursor container, its label text and its interactive children", () => {
  const text = [
    "- main [ref=e1]:",
    "  - generic [ref=e2] [cursor=pointer]:",
    "    - text: Card with",
    '    - link "link" [ref=e3]:',
    "      - /url: /x",
    "    - text: trailing prose is kept under a clickable node only",
    "  - generic [ref=e4]:",
    "    - text: dropped prose",
    '    - link "other" [ref=e5]:',
    "      - /url: /y",
  ].join("\n");
  assert.equal(
    render(text),
    [
      "- main [ref=e1]:",
      "  - generic [ref=e2] [cursor=pointer]:",
      "    - text: Card with",
      '    - link "link" [ref=e3]:',
      "      - /url: /x",
      "    - text: trailing prose is kept under a clickable node only",
      '  - link "other" [ref=e5]:',
      "    - /url: /y",
    ].join("\n"),
  );
});

test("a quoted name that spells a flag does not make a node clickable", () => {
  const text = ["- main [ref=e1]:", '  - paragraph "see [cursor=pointer] docs" [ref=e2]: Only prose here.'].join("\n");
  assert.equal(render(text), "");
});

test("printSnapshot keeps a filled field's value and the props of kept nodes", () => {
  const text = [
    "- search [ref=e1]:",
    "  - searchbox [ref=e2]:",
    "    - /placeholder: Search docs",
    "- main [ref=e3]:",
    '  - combobox "Sort" [ref=e4]: newest',
  ].join("\n");
  assert.equal(
    render(text),
    ["- search [ref=e1]:", "  - searchbox [ref=e2]:", "    - /placeholder: Search docs", "- main [ref=e3]:", '  - combobox "Sort" [ref=e4]: newest'].join("\n"),
  );
});

test("pruning and masking compose: the secret never reaches the printed snapshot", () => {
  const printed = render(SAMPLE, ["e7"]);
  assert.ok(printed.includes(`  - textbox [ref=e7]: ${PASSWORD_MASK}`));
  assert.ok(printed.includes('  - textbox "Query" [ref=e6]: typed text'));
  assert.ok(!printed.includes("secret"));
  assert.ok(!printed.includes("paragraph"));
});

test("printSnapshot turns a same-origin link into a path", () => {
  const text = [
    "- main [ref=e1]:",
    '  - link "Next" [ref=e2] [cursor=pointer]:',
    "    - /url: https://example.com/next?x=1#top",
    '  - link "Other" [ref=e3] [cursor=pointer]:',
    "    - /url: https://other.example/docs?a=b",
    '  - link "Quoted" [ref=e4] [cursor=pointer]:',
    '    - /url: "https://example.com/a: b"',
    '  - link "Mail" [ref=e5] [cursor=pointer]:',
    "    - /url: mailto:a@example.com",
  ].join("\n");
  const short = render(text, [], "https://example.com/dir/page.html");
  assert.ok(short.includes("    - /url: /next?x=1#top"));
  // Another origin keeps its host: the model has to know where the click leaves the site.
  assert.ok(short.includes("    - /url: https://other.example/docs?a=b"));
  // Quoting Playwright chose is kept, so the YAML still reads back the same value.
  assert.ok(short.includes('    - /url: "/a:%20b"'));
  assert.ok(short.includes("    - /url: mailto:a@example.com"));
});

test("printSnapshot leaves a snapshot alone without a usable base", () => {
  const text = '- main [ref=e1]:\n  - link "Next" [ref=e2]:\n    - /url: https://example.com/next';
  assert.equal(render(text, [], "about:blank"), render(text, [], "not a url"));
  assert.ok(render(text, [], "not a url").includes("https://example.com/next"));
});

test("empty nested landmarks drop their properties without removing adjacent controls", () => {
  const text = [
    "- main [ref=e1]:",
    "  - button [ref=e2]",
    "  - region [ref=e3]:",
    "    - /description: empty",
    "    - navigation [ref=e4]:",
    "      - text: no controls",
    "  - link [ref=e5]",
  ];
  assert.equal(render(text.join("\n")), [text[0], text[1], text[6]].join("\n"));
});

test("truncateSnapshot leaves a snapshot inside the budget alone", () => {
  assert.equal(truncateSnapshot("short"), "short");
  assert.equal(truncateSnapshot("- main [ref=e1]:"), "- main [ref=e1]:");
});

test("truncateSnapshot never exceeds the tool output budget", () => {
  const lines: string[] = [];
  for (let index = 0; index < 400; index += 1) lines.push(`  - link "item ${index} ${"x".repeat(120)}" [ref=e${index}]`);
  const text = truncateSnapshot(lines.join("\n"));
  assert.ok(text.length <= MAX_SNAPSHOT_CHARS + SNAPSHOT_TRUNCATED_SUFFIX.length);
  assert.ok(text.endsWith(SNAPSHOT_TRUNCATED_SUFFIX));
});

test("truncateSnapshot cuts at a line boundary", () => {
  const lines: string[] = [];
  for (let index = 0; index < 3_000; index += 1) lines.push(`- link "line ${index}"`);
  const cut = truncateSnapshot(lines.join("\n"));
  assert.ok(cut.endsWith(SNAPSHOT_TRUNCATED_SUFFIX));
  const body = cut.slice(0, -SNAPSHOT_TRUNCATED_SUFFIX.length);
  assert.ok(body.length <= MAX_SNAPSHOT_CHARS);
  assert.ok(/^- link "line \d+"$/m.test(body.split("\n").at(-1) ?? ""));
});

import assert from "node:assert/strict";
import { test } from "node:test";
import { maskPasswords, PASSWORD_MASK, pruneSnapshot, secretValueRefs, shortenUrls } from "../src/services/browser/aria";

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

test("secretValueRefs finds the filled text fields only", () => {
  assert.deepEqual(secretValueRefs(SAMPLE), ["e6", "e7"]);
  // A field without a value, another role, and a property line carry no secret.
  assert.deepEqual(secretValueRefs(["- main [ref=e1]:", '  - textbox "Empty" [ref=e2]', '  - combobox "Sort" [ref=e3]: asc', "  - /url: /a"].join("\n")), []);
});

test("maskPasswords blanks the value of a password field and nothing else", () => {
  const masked = maskPasswords(SAMPLE, new Set(["e7"]));
  assert.ok(masked.includes(`      - textbox [ref=e7]: ${PASSWORD_MASK}`));
  assert.ok(masked.includes('      - textbox "Query" [ref=e6]: typed text'));
  assert.ok(!masked.includes("secret"));
  // Every other line, indentation and order included, stays byte for byte.
  const before = SAMPLE.split("\n").filter((line) => !line.includes("[ref=e7]"));
  const after = masked.split("\n").filter((line) => !line.includes("[ref=e7]"));
  assert.deepEqual(after, before);
});

test("maskPasswords leaves a snapshot alone when nothing is masked", () => {
  assert.equal(maskPasswords(SAMPLE, new Set()), SAMPLE);
  assert.equal(maskPasswords(SAMPLE, new Set(["e9"])), SAMPLE);
});

test("a quoted name never hides the value boundary", () => {
  const text = ['- main [ref=e1]:', '  - textbox "Search: [ref=e9] site" [ref=e3]: typed'].join("\n");
  assert.deepEqual(secretValueRefs(text), ["e3"]);
  assert.ok(maskPasswords(text, new Set(["e3"])).includes(`  - textbox "Search: [ref=e9] site" [ref=e3]: ${PASSWORD_MASK}`));
});

test("a quoted value is replaced whole, so no fragment of it survives", () => {
  const text = ['- main [ref=e1]:', '  - textbox "Query" [ref=e2]: "a: b\\"c"'].join("\n");
  const masked = maskPasswords(text, new Set(["e2"]));
  assert.equal(masked, ['- main [ref=e1]:', `  - textbox "Query" [ref=e2]: ${PASSWORD_MASK}`].join("\n"));
});

test("pruneSnapshot keeps interactive nodes and the landmarks holding them", () => {
  assert.equal(
    pruneSnapshot(SAMPLE),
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

test("pruneSnapshot drops a landmark that holds nothing to act on", () => {
  const text = [
    "- main [ref=e1]:",
    '  - heading "Article" [level=1] [ref=e2]',
    '  - paragraph [ref=e3]: Only prose here.',
    "- contentinfo [ref=e4]:",
    '  - paragraph [ref=e5]: Footer prose.',
  ].join("\n");
  assert.equal(pruneSnapshot(text), "");
});

test("pruneSnapshot unwraps plain containers and keeps landmarks inside them", () => {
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
    pruneSnapshot(text),
    [
      '- navigation "Breadcrumb" [ref=e3]:',
      '  - link "Home" [ref=f1e4]',
      "- menu [ref=e6]:",
      '  - menuitem "Copy" [ref=e7]',
    ].join("\n"),
  );
});

test("pruneSnapshot keeps a clickable node whose role is not interactive", () => {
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
    pruneSnapshot(text),
    ["- main [ref=e1]:", '  - link "click here" [ref=e4] [cursor=pointer]:', '    - /url: ""', "  - paragraph [ref=e8] [cursor=pointer]: Close"].join("\n"),
  );
});

test("pruneSnapshot keeps a pointer-cursor container, its label text and its interactive children", () => {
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
    pruneSnapshot(text),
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
  assert.equal(pruneSnapshot(text), "");
});

test("pruneSnapshot keeps a filled field's value and the props of kept nodes", () => {
  const text = [
    "- search [ref=e1]:",
    "  - searchbox [ref=e2]:",
    "    - /placeholder: Search docs",
    "- main [ref=e3]:",
    '  - combobox "Sort" [ref=e4]: newest',
  ].join("\n");
  assert.equal(
    pruneSnapshot(text),
    ["- search [ref=e1]:", "  - searchbox [ref=e2]:", "    - /placeholder: Search docs", "- main [ref=e3]:", '  - combobox "Sort" [ref=e4]: newest'].join("\n"),
  );
});

test("pruning and masking compose: the secret never reaches the printed snapshot", () => {
  const printed = maskPasswords(pruneSnapshot(SAMPLE), new Set(["e7"]));
  assert.ok(printed.includes(`  - textbox [ref=e7]: ${PASSWORD_MASK}`));
  assert.ok(printed.includes('  - textbox "Query" [ref=e6]: typed text'));
  assert.ok(!printed.includes("secret"));
  assert.ok(!printed.includes("paragraph"));
});

test("shortenUrls turns a same-origin link into a path", () => {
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
  const short = shortenUrls(text, "https://example.com/dir/page.html");
  assert.ok(short.includes("    - /url: /next?x=1#top"));
  // Another origin keeps its host: the model has to know where the click leaves the site.
  assert.ok(short.includes("    - /url: https://other.example/docs?a=b"));
  // Quoting Playwright chose is kept, so the YAML still reads back the same value.
  assert.ok(short.includes('    - /url: "/a:%20b"'));
  assert.ok(short.includes("    - /url: mailto:a@example.com"));
});

test("shortenUrls leaves a snapshot alone without a usable base", () => {
  const text = '- main [ref=e1]:\n  - link "Next" [ref=e2]:\n    - /url: https://example.com/next';
  assert.equal(shortenUrls(text, "about:blank"), shortenUrls(text, "not a url"));
  assert.ok(shortenUrls(text, "not a url").includes("https://example.com/next"));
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
  assert.equal(pruneSnapshot(text.join("\n")), [text[0], text[1], text[6]].join("\n"));
});

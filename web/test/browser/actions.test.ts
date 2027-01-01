import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { BROWSER_ACTIONS, describeAction, normalizeKey, readActions } from "../../src/browser/actions";

test("all 17 actions parse in request order", () => {
  const commands = [
    { action: "open", url: "https://example.com/" },
    { action: "click", ref: "e1" },
    { action: "type", selector: "#name", text: "hello" },
    { action: "press", key: "Enter" },
    { action: "hover", ref: "e2" },
    { action: "hold", selector: "#hold" },
    { action: "drag", ref: "e3", toSelector: "#bin" },
    { action: "select", ref: "e4", value: "x" },
    { action: "upload", ref: "e5", files: [path.resolve("视频 1.mp4")] },
    { action: "scroll" },
    { action: "dialog", value: "accept", text: "hello" },
    { action: "back" }, { action: "forward" }, { action: "reload" },
  ];
  const names = new Set<string>();
  const expected = commands.map(step => step.action);
  for (const action of ["elements", "markdown", "screenshot"]) {
    const actions = readActions([...commands, { action }]);
    const parsed = actions.map((step) => step.action);
    assert.deepEqual(parsed, [...expected, action]);
    for (const name of parsed) names.add(name);
  }
  assert.equal(names.size, 17);
  assert.deepEqual(names, new Set(BROWSER_ACTIONS));
});

test("summaries fall back to refs without exposing selectors, form data, files or URL credentials", () => {
  const actions = readActions([
    { action: "open", url: "https://alice:secret@example.org:1234/path?token=secret" },
    { action: "click", ref: "e2" },
    { action: "type", selector: "#private", text: "secret" },
    { action: "press", key: "ctrl+enter" },
    { action: "scroll" },
    { action: "drag", ref: "e3", toRef: "e4" },
    { action: "select", ref: "e5", value: "secret" },
    { action: "upload", selector: "#private", files: [path.resolve("secret.txt")] },
    { action: "dialog", value: "accept", text: "secret" },
    { action: "screenshot" },
  ]);
  assert.deepEqual(actions.map(describeAction), ["open(example.org)", "click(e2)", "type", "press(Control+Enter)", "scroll(down)", "drag(e3, e4)", "select(e5)", "upload", "dialog(accept)", "screenshot"]);
});

test("normalize model fields and preserve literal text without copying unrelated values", () => {
  const actions = readActions([
    { action: " click ", selector: "#go", text: "unused" },
    { action: "type", ref: "e1", text: "42" },
    { action: "type", ref: "e1", text: "  verbatim\n" },
    { action: "press", key: " Ctrl+Enter ", ref: " " },
    { action: "scroll", direction: "UP", selector: "#list", amount: 100 },
    { action: "dialog", value: "DISMISS" },
    { action: "reload", ref: "e2" },
  ]);
  assert.deepEqual(actions, [
    { action: "click", target: { ref: "", selector: "#go" } },
    { action: "type", target: { ref: "e1", selector: "" }, text: "42" },
    { action: "type", target: { ref: "e1", selector: "" }, text: "  verbatim\n" },
    { action: "press", key: "Control+Enter", target: null },
    { action: "scroll", direction: "up", target: { ref: "", selector: "#list" } },
    { action: "dialog", value: "dismiss", text: "" },
    { action: "reload" },
  ]);
});

test("only a single final observation is allowed", () => {
  for (const action of ["elements", "markdown", "screenshot"]) {
    assert.equal(readActions([{ action }])[0].action, action);
    for (const next of ["click", "elements", "markdown", "screenshot"]) {
      assert.throws(() => readActions([{ action }, { action: next, ref: "e1" }]), /Step 1.*must be last/);
    }
  }
});

test("unknown actions and invalid fields report the failing step with distinct codes", () => {
  const open = { action: "open", url: "https://example.org" };
  assert.throws(() => readActions([open, { action: "wait" }]), {
    code: "INVALID_ACTION", message: /Step 2 action must be one of/,
  });
  assert.throws(() => readActions([open, { action: "click" }]), {
    code: "INVALID_REQUEST", message: /Step 2 \(click\).*ref/,
  });
});

test("reject an invalid batch before executing even its first step", () => {
  for (const invalid of [null, "click", [], [null], ["click"]]) assert.throws(() => readActions(invalid), /actions|Step 1/);
  assert.throws(() => readActions([{ action: "reload" }, { action: "press" }]), /Step 2.*key/);
  for (const url of [null, 123, "file:///etc/passwd", "/relative", "http://", "https:example.com"]) {
    assert.throws(() => readActions([{ action: "reload" }, { action: "open", url }]), /Step 2.*url/);
  }
  assert.throws(() => readActions([{ action: "click", ref: {} }]), /ref/);
  for (const text of [42, true, null, []]) {
    assert.throws(() => readActions([{ action: "type", ref: "e1", text }]), /text must be a string/);
  }
  assert.throws(() => readActions([{ action: "click", ref: null, selector: "a" }]), /ref must be a string/);
  assert.throws(() => readActions([{ action: "wait" }]), /action/);
  assert.throws(() => readActions([{ action: "type", ref: "e1" }]), /text/);
  assert.throws(() => readActions([{ action: "select", ref: "e1" }]), /value/);
  assert.throws(() => readActions([{ action: "scroll", direction: "left" }]), /direction/);
  assert.throws(() => readActions([{ action: "dialog", value: "ok" }]), /value/);
  assert.throws(() => readActions([{ action: "drag", ref: "e1" }]), /toRef/);
  for (const action of ["hold", "hover", "click", "drag"]) assert.throws(() => readActions([{ action }]), /ref/);
});

test("normalizeKey speaks the key names a model and a user write", () => {
  assert.equal(normalizeKey("Alt+Left"), "Alt+ArrowLeft");
  assert.equal(normalizeKey("Ctrl+R"), "Control+R");
  assert.equal(normalizeKey("ctrl+shift+tab"), "Control+Shift+Tab");
  assert.equal(normalizeKey("Esc"), "Escape");
  assert.equal(normalizeKey("Return"), "Enter");
  assert.equal(normalizeKey("Cmd+K"), "Meta+K");
  assert.equal(normalizeKey("f5"), "F5");
  assert.equal(normalizeKey("Enter"), "Enter");
  assert.equal(normalizeKey("a"), "a");
  assert.equal(normalizeKey("+"), "+");
  assert.equal(normalizeKey("  "), "");
});

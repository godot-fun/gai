import assert from "node:assert/strict";
import { createServer } from "node:http";
import { mkdtemp, rm, stat, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test, type TestContext } from "node:test";
import type { BrowserResult } from "../src/services/browser/browser-types";
import { baseUrl, client } from "./server-client";

async function openExample(t: TestContext, sessionId: number): Promise<BrowserResult> {
  t.after(async () => { await client.post(`${baseUrl}/browser/close`, { sessionId }); });
  return execute([{ action: "open", url: "https://example.com/" }], sessionId);
}

async function execute(actions: unknown[], sessionId: number, screenshotPath?: string): Promise<BrowserResult> {
  const response = await client.post<BrowserResult>(`${baseUrl}/browser/execute`, { sessionId, actions, screenshotPath });
  assert.equal(response.status, 200);
  return response.data;
}

/** A local page, its browser session and a private directory for the duration of one test. */
async function openFixture(t: TestContext, sessionId: number, html: string, onRequest?: (url: string) => void) {
  const directory = await mkdtemp(path.join(os.tmpdir(), "gai-browser-"));
  t.after(() => rm(directory, { recursive: true, force: true }));
  const server = createServer((req, res) => {
    onRequest?.(req.url ?? "");
    res.setHeader("Content-Type", "text/html; charset=utf-8");
    res.end(html);
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  t.after(() => { server.close(); });
  t.after(async () => { await client.post(`${baseUrl}/browser/close`, { sessionId }); });
  const address = server.address();
  assert.ok(address && typeof address === "object");
  const url = `http://127.0.0.1:${address.port}/`;
  const opened = await execute([{ action: "open", url }, { action: "elements" }], sessionId);
  assert.ok(opened.ok, opened.error);
  assert.equal(opened.completedActions, 2);
  assert.equal(opened.observation, "elements");
  return { directory, url, opened, screenshot: path.join(directory, "result.png") };
}

test("open navigates and observe elements returns refs", async (t) => {
  const opened = await openExample(t, 1);
  assert.equal(opened.ok, true);
  assert.equal(opened.url, "https://example.com/");
  assert.equal(opened.snapshot, "");

  const observed = await execute([{ action: "elements" }], 1);
  // The snapshot is Playwright's aria YAML: indented nodes, refs as `[ref=e3]`.
  assert.match(observed.snapshot, /^\s*- link "Learn more" \[ref=(?:f\d+)?e\d+\]/m);
  assert.equal(observed.markdown, "");
});

test("integer sessionId isolates browser pages and rejects strings", async (t) => {
  const first = await openExample(t, 2);
  const second = await openExample(t, 3);
  assert.equal(first.ok, true);
  assert.equal(second.ok, true);

  const firstObserved = await execute([{ action: "markdown" }], 2);
  const secondObserved = await execute([{ action: "markdown" }], 3);
  assert.equal(firstObserved.ok, true);
  assert.equal(secondObserved.ok, true);

  const integerRejected = await client.post(`${baseUrl}/browser/execute`, { actions: [{ action: "open", url: "https://example.com/" }], sessionId: "browser-test-string" }, { validateStatus: () => true });
  assert.equal(integerRejected.status, 400);
});

test("action clicks an observed ref and always captures a screenshot", async (t) => {
  await openExample(t, 4);
  const observed = await execute([{ action: "elements" }], 4);
  const ref = /link "Learn more" \[ref=((?:f\d+)?e\d+)\]/.exec(observed.snapshot)?.[1] ?? "";
  assert.notEqual(ref, "", observed.snapshot);

  const directory = await mkdtemp(path.join(os.tmpdir(), "gai-browser-"));
  const screenshotPath = path.join(directory, "action.png");
  try {
    const result = await execute([{ action: "click", ref }], 4, screenshotPath);
    assert.equal(result.ok, true);
    assert.ok(result.url.startsWith("https://www.iana.org/"));
    assert.equal(result.snapshot, "");
    assert.equal(result.screenshotPath, screenshotPath);
    assert.ok((await stat(screenshotPath)).size > 0);
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

test("action reports a stale ref without returning a snapshot", async (t) => {
  await openExample(t, 5);
  const directory = await mkdtemp(path.join(os.tmpdir(), "gai-browser-"));
  try {
    const result = await execute([{ action: "click", ref: "e999" }], 5, path.join(directory, "failed.png"));
    assert.equal(result.ok, false);
    assert.equal(result.failedAction, 1);
    assert.equal(result.completedActions, 0);
    assert.ok(result.error.includes("e999"));
    assert.equal(result.snapshot, "");
    assert.notEqual(result.screenshotPath, "");
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

test("observe supports markdown and screenshot modes", async (t) => {
  await openExample(t, 6);
  const markdown = await execute([{ action: "markdown" }], 6);
  assert.ok(markdown.markdown.includes("documentation examples"));
  assert.equal(markdown.snapshot, "");

  const directory = await mkdtemp(path.join(os.tmpdir(), "gai-browser-"));
  const screenshotPath = path.join(directory, "observe.png");
  try {
    const screenshot = await execute([{ action: "screenshot" }], 6, screenshotPath);
    assert.equal(screenshot.observation, "screenshot");
    assert.equal(screenshot.screenshotPath, screenshotPath);
    assert.ok((await stat(screenshotPath)).size > 0);

    // The other views accept a screenshot path too, so their bubbles can carry a preview.
    const previewPath = path.join(directory, "preview.png");
    const elements = await execute([{ action: "elements" }], 6, previewPath);
    assert.equal(elements.screenshotPath, previewPath);
    assert.ok(elements.snapshot.includes("[ref="));
    assert.ok((await stat(previewPath)).size > 0);
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

test("malformed batches are rejected before even creating a session", async () => {
  const open = { action: "open", url: "https://example.com/" };
  for (const actions of [
    [], [open, { action: "press" }], [open, { action: "elements" }, { action: "back" }],
    [open, { action: "screenshot" }], [open, { action: "open", url: "file:///test.html" }],
  ]) {
    const response = await client.post(`${baseUrl}/browser/execute`, { sessionId: 7, actions }, { validateStatus: () => true });
    assert.equal(response.status, 400);
    assert.equal(response.data.error.code, "INVALID_REQUEST");
  }
  const unknownAction = await client.post(`${baseUrl}/browser/execute`, { sessionId: 7, actions: [open, { action: "eval" }] }, { validateStatus: () => true });
  assert.equal(unknownAction.status, 400);
  assert.equal(unknownAction.data.error.code, "INVALID_ACTION");
  const noPage = await client.post(`${baseUrl}/browser/execute`, { sessionId: 7, actions: [{ action: "elements" }] }, { validateStatus: () => true });
  assert.equal(noPage.status, 400);
  assert.equal(noPage.data.error.code, "BROWSER_SESSION_NOT_FOUND");
  assert.match(noPage.data.error.message, /start.*open/i);
});

test("an invalid later action or preview path cannot trigger an earlier click", async (t) => {
  await openFixture(t, 81, '<title>Idle</title><button onclick="document.title=1">Submit</button>');
  const click = { action: "click", selector: "button" };
  for (const body of [
    { actions: [click, { action: "press" }] },
    { actions: [click, { action: "type", selector: "input", text: 42 }] },
    { actions: [click], screenshotPath: "relative.png" },
  ]) {
    const response = await client.post(`${baseUrl}/browser/execute`, { sessionId: 81, ...body }, { validateStatus: () => true });
    assert.equal(response.status, 400);
    const check = await execute([{ action: "elements" }], 81);
    assert.equal(check.title, "Idle");
  }
});

test("fill, press and observe the resulting page in a single request", async (t) => {
  const { opened, screenshot } = await openFixture(t, 82, `<input aria-label="Name" onkeydown="if(event.key==='Enter')document.title=this.value">`);
  const ref = /textbox "Name" \[ref=(\w+)\]/.exec(opened.snapshot)?.[1];
  assert.ok(ref, opened.snapshot);
  const result = await execute([{ action: "type", ref, text: "Ada" }, { action: "press", key: "Enter" }, { action: "elements" }], 82, screenshot);
  assert.ok(result.ok, result.error);
  assert.equal(result.title, "Ada");
  assert.equal(result.summary, "type(Name, Ada)\npress(Enter)\nelements");
  assert.match(result.snapshot, /Ada/);
  assert.equal(result.observation, "elements");
  assert.equal(result.completedActions, 3);
  assert.equal(result.failedAction, 0);
  assert.equal(result.screenshotPath, screenshot);
});

test("press sends the key to the specified element and hides its selector", async (t) => {
  await openFixture(t, 109, `
    <input autofocus onkeydown="document.title='wrong input'">
    <input id="other" onkeydown="document.title=this.id+' '+event.key">`);
  const result = await execute([{ action: "press", selector: "#other", key: "esc" }], 109);
  assert.ok(result.ok, result.error);
  assert.equal(result.title, "other Escape");
  assert.equal(result.summary, "press(Escape)");
});

test("summary shows typed text with pre-action labels, excluding passwords, codes and existing values", async (t) => {
  await openFixture(t, 108, `
    <label for="pw">Password</label><input id="pw" type="password">
    <label for="search"><input id="nested" type="password" aria-label="PIN"></label>
    <input autocomplete="one-time-code" aria-label="OTP">
    <input id="search" placeholder="Search">
    <span id="label">保存</span><button aria-labelledby="label" onclick="this.remove()">Go</button>
    <div contenteditable="true">private draft</div>
    <textarea>private notes</textarea>
    <label><span>User</span><input id="user" value="private name"></label>
    <input type="submit" value="Sign in">
    <button title="Close"></button>`);
  const result = await execute([
    { action: "type", selector: "#pw", text: "secret" },
    { action: "type", selector: "#nested", text: "9876" },
    { action: "type", selector: "[autocomplete]", text: "123456" },
    { action: "type", selector: "[placeholder]", text: "Godot Engine" },
    { action: "click", selector: "[aria-labelledby]" },
    { action: "hover", selector: "[contenteditable]" },
    { action: "hover", selector: "textarea" },
    { action: "hover", selector: "#user" },
    { action: "hover", selector: "[type=submit]" },
    { action: "hover", selector: "[title]" },
  ], 108);
  assert.ok(result.ok, result.error);
  assert.equal(result.summary, "type(Password, ••••)\ntype(PIN, ••••)\ntype(OTP, ••••)\ntype(Search, Godot Engine)\nclick(保存)\nhover\nhover\nhover(User)\nhover(Sign in)\nhover(Close)");
});

test("hover, select and scroll to a target before observing the result", async (t) => {
  const { screenshot } = await openFixture(t, 83, `<title>Ready</title>
    <button onmouseenter="document.title='Hovered'">Start</button>
    <select aria-label="Choice" onchange="document.title+=' '+this.value"><option>A</option><option>B</option></select>
    <div style="height:200vh"></div><button id="last">End</button>`);
  const result = await execute([
    { action: "hover", selector: "button" },
    { action: "select", selector: "select", value: "B" },
    { action: "scroll", direction: "down" },
    { action: "scroll", selector: "#last" },
    { action: "screenshot" },
  ], 83, screenshot);
  assert.ok(result.ok, result.error);
  assert.equal(result.title, "Hovered B");
  assert.equal(result.summary, "hover(Start)\nselect(Choice)\nscroll(down)\nscroll(End)\nscreenshot");
  assert.equal(result.completedActions, 5);
  assert.equal(result.observation, "screenshot");
  assert.ok((await stat(screenshot)).size > 0);
});

test("navigation, history and Markdown use the final document in the batch", async (t) => {
  const { url } = await openFixture(t, 84, `<article><p id="path"></p></article>
    <script>document.querySelector("#path").textContent="Reading the final page at " + location.pathname</script>`);
  const open = { action: "open", url: url + "second" };
  const back = await execute([open, { action: "back" }], 84);
  assert.equal(back.url, url);
  const result = await execute([{ action: "forward" }, { action: "reload" }, { action: "markdown" }], 84);
  assert.ok(result.ok, result.error);
  assert.equal(result.url, url + "second");
  assert.match(result.markdown, /final page at \/second/);
  assert.equal(result.observation, "markdown");
  assert.equal(result.completedActions, 3);
});

test("a runtime miss reports the completed prefix and skips subsequent edits", async (t) => {
  const { screenshot } = await openFixture(t, 85, '<input aria-label="Name" oninput="document.title=this.value">');
  const type = { action: "type", selector: "input", text: "Done" };
  const result = await execute([type, { action: "click", ref: "e999" }, { ...type, text: "Skipped" }, { action: "screenshot" }], 85, screenshot);
  assert.equal(result.ok, false);
  assert.equal(result.completedActions, 1);
  assert.equal(result.failedAction, 2);
  assert.equal(result.title, "Done");
  assert.equal(result.summary, "type(Name, Done)\nclick(e999)\ntype(skipped)\nscreenshot(skipped)");
  assert.equal(result.observation, "");
  assert.equal(result.screenshotPath, screenshot);
});

test("a selector waits for an input inserted by the previous action", async (t) => {
  await openFixture(t, 87, `<input id="first"><script>
    first.oninput = () => setTimeout(() => {
      const input = document.createElement("input");
      input.id = "late";
      input.oninput = () => document.title = input.value;
      document.body.append(input);
    }, 250);
  </script>`);
  const result = await execute([
    { action: "type", selector: "#first", text: "start" },
    { action: "type", selector: "#late", text: "ready" },
  ], 87);
  assert.ok(result.ok, result.error);
  assert.equal(result.title, "ready");
});

test("a delayed native dialog interrupts the preview and can be dismissed in the next call", async (t) => {
  const { screenshot } = await openFixture(t, 88,
    `<input oninput="setTimeout(() => {confirm('Continue?'); document.title='Resumed'}, 15)">`);
  const result = await execute([{ action: "type", selector: "input", text: "start" }], 88, screenshot);
  assert.ok(result.ok, result.error);
  assert.deepEqual(result.dialog, { type: "confirm", message: "Continue?" });
  assert.equal(result.screenshotPath, "");
  const resumed = await execute([{ action: "dialog", value: "dismiss" }], 88);
  assert.equal(resumed.title, "Resumed");
});

test("disconnecting during a click prevents the remaining actions from running", async (t) => {
  const controller = new AbortController();
  const { screenshot } = await openFixture(t, 86, `<title>Ready</title>
    <button onclick="document.title='Clicked';fetch('/clicked')">Start</button>
    <input oninput="document.title='Unexpected edit'">`, (url) => {
    if (url === "/clicked") controller.abort();
  });
  const actions = [{ action: "click", selector: "button" }, { action: "type", selector: "input", text: "skip" }];
  await assert.rejects(client.post(`${baseUrl}/browser/execute`, { sessionId: 86, actions, screenshotPath: screenshot },
    { signal: controller.signal }), { code: "ERR_CANCELED" });
  // This observation queues behind the cancelled call, so no arbitrary sleep is necessary.
  const result = await execute([{ action: "elements" }], 86);
  assert.equal(result.title, "Clicked");
  await assert.rejects(stat(screenshot), { code: "ENOENT" });
});

test("action validates fields belonging to each action", async (t) => {
  const screenshotPath = path.join(os.tmpdir(), `gai-browser-${Date.now()}.png`);
  await openExample(t, 8);
  const ignored = await client.post(`${baseUrl}/browser/execute`, { sessionId: 8, actions: [{ action: "click", ref: "e999", direction: "left" }], screenshotPath }, { validateStatus: () => true });
  assert.equal(ignored.status, 200);
  assert.equal(ignored.data.error.includes("direction"), false);

  const rejected = await client.post(`${baseUrl}/browser/execute`, { sessionId: 8, actions: [{ action: "scroll", direction: "left" }], screenshotPath }, { validateStatus: () => true });
  assert.equal(rejected.status, 400);
  assert.ok(rejected.data.error.message.includes("direction"));
  await rm(screenshotPath, { force: true });
});

test("a click can navigate in place and the next click can open a delayed popup", async (t) => {
  const { screenshot } = await openFixture(t, 98, `<a href="/next">Next</a>
    <button onclick="setTimeout(() => window.open('/popup'), 200)">Open</button>`);
  const sameTab = await execute([{ action: "click", selector: "a" }], 98, screenshot);
  assert.ok(sameTab.ok, sameTab.error);
  assert.equal(new URL(sameTab.url).pathname, "/next");
  const popup = await execute([{ action: "click", selector: "button" }, { action: "elements" }], 98, screenshot);
  assert.ok(popup.ok, popup.error);
  assert.equal(new URL(popup.url).pathname, "/popup");
  assert.equal(popup.summary, "click(Open)\nelements");
  assert.equal(popup.observation, "elements");
  assert.match(popup.snapshot, /button "Open"/);
});

test("a click on a nested link label follows target=_blank before the next action", async (t) => {
  await openFixture(t, 90, `<a href="/linked" target="_blank"><span>Visit</span></a>
    <input oninput="document.title=this.value">`);
  const result = await execute([
    { action: "click", selector: "span" },
    { action: "type", selector: "input", text: "popup" },
  ], 90);
  assert.ok(result.ok, result.error);
  assert.equal(new URL(result.url).pathname, "/linked");
  assert.equal(result.title, "popup");
  assert.equal(result.summary, "click(Visit)\ntype(popup)");
});

test("a delegated handler can open a popup after an ordinary button has settled", async (t) => {
  await openFixture(t, 89, `<button>Open</button><script>
    document.addEventListener("click", () => setTimeout(() => window.open("/later"), 450));
  </script>`);
  const result = await execute([{ action: "click", selector: "button" }, { action: "elements" }], 89);
  assert.ok(result.ok, result.error);
  assert.equal(new URL(result.url).pathname, "/later");
  assert.match(result.snapshot, /button "Open"/);
});

test("a confirm can lead straight to a prompt, with no screenshot until both are answered", async (t) => {
  const { screenshot } = await openFixture(t, 96, `<button onclick="if(confirm('Continue?')) document.title=prompt('Name?')">Go</button>`);
  const click = { action: "click", selector: "button" };
  const accept = { action: "dialog", value: "accept" };
  const opened = await execute([click], 96, screenshot);
  assert.ok(opened.ok, opened.error);
  assert.deepEqual(opened.dialog, { type: "confirm", message: "Continue?" });
  assert.equal(opened.screenshotPath, "");

  const next = await execute([accept], 96, screenshot);
  assert.ok(next.ok, next.error);
  assert.deepEqual(next.dialog, { type: "prompt", message: "Name?" });
  assert.equal(next.screenshotPath, "");
  assert.equal(next.screenshotError, "");

  const answered = await execute([{ ...accept, text: "Ada" }], 96, screenshot);
  assert.ok(answered.ok, answered.error);
  assert.equal(answered.title, "Ada");
  assert.equal(answered.dialog, null);
  assert.equal(answered.screenshotPath, screenshot);

  const batch = await execute([click, accept, { ...accept, text: "Lin" }], 96, screenshot);
  assert.ok(batch.ok, batch.error);
  assert.equal(batch.title, "Lin");
});

test("hold presses the left button for one second and releases it", async (t) => {
  const { screenshot } = await openFixture(t, 95, `<title>Waiting</title><button onpointerdown="if(event.button===0) this.start=event.timeStamp"
    onpointerup="document.title=event.timeStamp-this.start">Hold</button>`);
  const result = await execute([{ action: "hold", selector: "button" }], 95, screenshot);
  assert.equal(result.ok, true, result.error);
  assert.ok(Number(result.title) >= 900 && Number(result.title) < 2000, result.title);
});

test("drag requires both a source and a drop target before touching the page", async () => {
  const screenshotPath = path.join(os.tmpdir(), "drag.png");
  for (const step of [{ toRef: "e2" }, { ref: "e1" }, { selector: "#card", toSelector: " " }]) {
    const body = { sessionId: 93, actions: [{ action: "drag", ...step }], screenshotPath };
    const response = await client.post(`${baseUrl}/browser/execute`, body, { validateStatus: () => true });
    assert.equal(response.status, 400);
    assert.equal(response.data.error.code, "INVALID_REQUEST");
  }
});

test("drag supports HTML drops by ref and pointer drags by selector", async (t) => {
  const { screenshot } = await openFixture(t, 94, `<title>Waiting</title>
    <div role="button" id="card" draggable="true" ondragstart="event.dataTransfer.setData('text/plain',this.id)">Card</div>
    <div role="button" id="box" ondragover="event.preventDefault()"
      ondrop="event.preventDefault();document.title='Dropped '+event.dataTransfer.getData('text/plain')">Box</div>
    <div id="handle" style="user-select:none" onpointerdown="this.moves=0;this.setPointerCapture(event.pointerId)"
      onpointermove="if(event.buttons) this.moves++"
      onpointerup="if(this.moves>1) document.title=document.elementFromPoint(event.clientX,event.clientY).id">Handle</div>`);
  const observed = await execute([{ action: "elements" }], 94);
  const ref = /button "Card" \[ref=(\w+)\]/.exec(observed.snapshot)?.[1];
  const toRef = /button "Box" \[ref=(\w+)\]/.exec(observed.snapshot)?.[1];
  assert.ok(ref && toRef, observed.snapshot);
  const first = await execute([{ action: "drag", ref, toRef }], 94, screenshot);
  assert.equal(first.ok, true, first.error);
  assert.equal(first.title, "Dropped card");
  assert.equal(first.summary, "drag(Card, Box)");
  const second = await execute([{ action: "drag", selector: "#handle", toSelector: "#box" }], 94, screenshot);
  assert.equal(second.ok, true, second.error);
  assert.equal(second.title, "box");
  assert.equal(second.summary, "drag(Handle, Box)");
  assert.equal(second.screenshotPath, screenshot);
});

test("upload rejects invalid files before opening the page", async () => {
  for (const files of [[], "file", [123], ["relative.txt"]]) {
    const actions = [{ action: "upload", ref: "e1", files }];
    const screenshotPath = path.join(os.tmpdir(), "upload.png");
    const response = await client.post(`${baseUrl}/browser/execute`, { sessionId: 91, actions, screenshotPath }, { validateStatus: () => true });
    assert.equal(response.status, 400);
    assert.match(JSON.stringify(response.data), /files/);
  }
});

test("upload selects hidden input files and handles a chooser button by ref", async (t) => {
  const { directory, screenshot } = await openFixture(t, 92, `<title>Waiting</title><input type="file" multiple hidden id="media"
    onchange="document.title=Array.from(this.files,f=>f.name).join(',')">
    <button onclick="document.querySelector('#media').click()">Choose</button>`);
  const files = ["one file.txt", "two.txt"].map((name) => path.join(directory, name));
  await Promise.all(files.map((file) => writeFile(file, "test")));
  const direct = await execute([{ action: "upload", selector: "#media", files }], 92, screenshot);
  assert.equal(direct.ok, true, direct.error);
  assert.equal(direct.title, "one file.txt,two.txt");
  assert.equal(direct.summary, "upload");
  const accidental = await execute([{ action: "click", selector: "button" }, { action: "elements" }], 92);
  assert.equal(accidental.ok, true, accidental.error);
  assert.equal(accidental.title, "one file.txt,two.txt");
  const observed = await execute([{ action: "elements" }], 92);
  const ref = /Choose"[^\n]*\[ref=((?:f\d+)?e\d+)\]/.exec(observed.snapshot)?.[1];
  assert.ok(ref, observed.snapshot);
  const missing = await execute([{ action: "upload", ref, files: [path.join(directory, "missing.txt")] }], 92, screenshot);
  assert.equal(missing.ok, false);
  assert.match(missing.error, /missing.txt/);
  const chooser = await execute([{ action: "upload", ref, files: files.slice(1) }], 92, screenshot);
  assert.equal(chooser.ok, true, chooser.error);
  assert.equal(chooser.title, "two.txt");
  assert.equal(chooser.summary, "upload(Choose)");
});

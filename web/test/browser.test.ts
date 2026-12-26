import assert from "node:assert/strict";
import { createServer } from "node:http";
import { mkdtemp, rm, stat, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test, type TestContext } from "node:test";
import type { BrowserObserveMode, BrowserResult } from "../src/services/browser/browser-types";
import { baseUrl, client } from "./server-client";

async function open(url: string, sessionId: number): Promise<BrowserResult> {
  const response = await client.post<BrowserResult>(`${baseUrl}/browser/open`, { url, sessionId });
  assert.equal(response.status, 200);
  return response.data;
}

async function observe(mode: BrowserObserveMode, screenshotPath: string | undefined, sessionId: number): Promise<BrowserResult> {
  const response = await client.post<BrowserResult>(`${baseUrl}/browser/observe`, { mode, screenshotPath, sessionId });
  assert.equal(response.status, 200);
  return response.data;
}

async function act(steps: unknown[], screenshotPath: string, sessionId: number): Promise<BrowserResult> {
  const response = await client.post<BrowserResult>(`${baseUrl}/browser/action`, { steps, screenshotPath, sessionId });
  assert.equal(response.status, 200);
  return response.data;
}

/** A local page, its browser session and a private directory for the duration of one test. */
async function openFixture(t: TestContext, sessionId: number, html: string) {
  const directory = await mkdtemp(path.join(os.tmpdir(), "gai-browser-"));
  t.after(() => rm(directory, { recursive: true, force: true }));
  const server = createServer((_req, res) => {
    res.setHeader("Content-Type", "text/html; charset=utf-8");
    res.end(html);
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  t.after(() => { server.close(); });
  t.after(async () => { await client.post(`${baseUrl}/browser/close`, { sessionId }); });
  const address = server.address();
  assert.ok(address && typeof address === "object");
  const opened = await open(`http://127.0.0.1:${address.port}/`, sessionId);
  assert.ok(opened.ok, opened.error);
  return { directory, screenshot: path.join(directory, "result.png") };
}

test("open navigates and observe elements returns refs", async () => {
  const opened = await open("https://example.com/", 1);
  assert.equal(opened.ok, true);
  assert.equal(opened.url, "https://example.com/");
  assert.equal(opened.snapshot, "");

  const observed = await observe("elements", undefined, 1);
  // The snapshot is Playwright's aria YAML: indented nodes, refs as `[ref=e3]`.
  assert.match(observed.snapshot, /^\s*- link "Learn more" \[ref=(?:f\d+)?e\d+\]/m);
  assert.equal(observed.markdown, "");
});

test("integer sessionId isolates browser pages and rejects strings", async () => {
  const first = await open("https://example.com/", 2);
  const second = await open("https://example.com/", 3);
  assert.equal(first.ok, true);
  assert.equal(second.ok, true);

  const firstObserved = await observe("markdown", undefined, 2);
  const secondObserved = await observe("markdown", undefined, 3);
  assert.equal(firstObserved.ok, true);
  assert.equal(secondObserved.ok, true);

  const integerRejected = await client.post(`${baseUrl}/browser/open`, { url: "https://example.com/", sessionId: "browser-test-string" }, { validateStatus: () => true });
  assert.equal(integerRejected.status, 400);
});

test("action clicks an observed ref and always captures a screenshot", async () => {
  await open("https://example.com/", 4);
  const observed = await observe("elements", undefined, 4);
  const ref = /link "Learn more" \[ref=((?:f\d+)?e\d+)\]/.exec(observed.snapshot)?.[1] ?? "";
  assert.notEqual(ref, "", observed.snapshot);

  const directory = await mkdtemp(path.join(os.tmpdir(), "gai-browser-"));
  const screenshotPath = path.join(directory, "action.png");
  try {
    const result = await act([{ action: "click", ref }], screenshotPath, 4);
    assert.equal(result.ok, true);
    assert.ok(result.url.startsWith("https://www.iana.org/"));
    assert.equal(result.snapshot, "");
    assert.equal(result.screenshotPath, screenshotPath);
    assert.ok((await stat(screenshotPath)).size > 0);
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

test("action reports a stale ref without returning a snapshot", async () => {
  await open("https://example.com/", 5);
  const directory = await mkdtemp(path.join(os.tmpdir(), "gai-browser-"));
  try {
    const result = await act([{ action: "click", ref: "e999" }], path.join(directory, "failed.png"), 5);
    assert.equal(result.ok, false);
    assert.ok(result.error.includes("e999"));
    assert.equal(result.snapshot, "");
    assert.notEqual(result.screenshotPath, "");
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

test("observe supports markdown and screenshot modes", async () => {
  await open("https://example.com/", 6);
  const markdown = await observe("markdown", undefined, 6);
  assert.ok(markdown.markdown.includes("documentation examples"));
  assert.equal(markdown.snapshot, "");

  const directory = await mkdtemp(path.join(os.tmpdir(), "gai-browser-"));
  const screenshotPath = path.join(directory, "observe.png");
  try {
    const screenshot = await observe("screenshot", screenshotPath, 6);
    assert.equal(screenshot.screenshotPath, screenshotPath);
    assert.ok((await stat(screenshotPath)).size > 0);

    // The other views accept a screenshot path too, so their bubbles can carry a preview.
    const previewPath = path.join(directory, "preview.png");
    const elements = await observe("elements", previewPath, 6);
    assert.equal(elements.screenshotPath, previewPath);
    assert.ok(elements.snapshot.includes("[ref="));
    assert.ok((await stat(previewPath)).size > 0);
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

test("browser endpoints reject malformed requests before touching the page", async () => {
  const unknownAction = await client.post(`${baseUrl}/browser/action`, { sessionId: 7, steps: [{ action: "eval" }], screenshotPath: "C:/tmp/a.png" }, { validateStatus: () => true });
  assert.equal(unknownAction.status, 400);
  assert.equal(unknownAction.data.error.code, "INVALID_ACTION");

  const noScreenshot = await client.post(`${baseUrl}/browser/action`, { sessionId: 7, steps: [{ action: "reload" }] }, { validateStatus: () => true });
  assert.equal(noScreenshot.status, 400);

  const gotoAction = await client.post(`${baseUrl}/browser/action`, { sessionId: 7, steps: [{ action: "goto", url: "https://example.com" }], screenshotPath: "C:/tmp/a.png" }, { validateStatus: () => true });
  assert.equal(gotoAction.status, 400);
  assert.equal(gotoAction.data.error.code, "INVALID_ACTION");

  const badMode = await client.post(`${baseUrl}/browser/observe`, { sessionId: 7, mode: "dom" }, { validateStatus: () => true });
  assert.equal(badMode.status, 400);

  const screenshotWithoutPath = await client.post(`${baseUrl}/browser/observe`, { sessionId: 7, mode: "screenshot" }, { validateStatus: () => true });
  assert.equal(screenshotWithoutPath.status, 400);
});

test("observing a missing session tells the caller how to open a page", async () => {
  const response = await client.post(`${baseUrl}/browser/observe`, { sessionId: 97, mode: "elements" }, { validateStatus: () => true });
  assert.equal(response.status, 400);
  assert.equal(response.data.error.code, "BROWSER_SESSION_NOT_FOUND");
  assert.match(response.data.error.message, /browser_open/);
});

test("action validates fields belonging to each action", async () => {
  const screenshotPath = path.join(os.tmpdir(), `gai-browser-${Date.now()}.png`);
  await open("https://example.com/", 8);
  const ignored = await client.post(`${baseUrl}/browser/action`, { sessionId: 8, steps: [{ action: "click", ref: "e999", direction: "left" }], screenshotPath }, { validateStatus: () => true });
  assert.equal(ignored.status, 200);
  assert.equal(ignored.data.error.includes("direction"), false);

  const rejected = await client.post(`${baseUrl}/browser/action`, { sessionId: 8, steps: [{ action: "scroll", direction: "left" }], screenshotPath }, { validateStatus: () => true });
  assert.equal(rejected.status, 400);
  assert.ok(rejected.data.error.message.includes("direction"));
  await rm(screenshotPath, { force: true });
});

test("a click can navigate in place and the next click can open a delayed popup", async (t) => {
  const { screenshot } = await openFixture(t, 98, `<a href="/next">Next</a>
    <button onclick="setTimeout(() => window.open('/popup'), 200)">Open</button>`);
  const sameTab = await act([{ action: "click", selector: "a" }], screenshot, 98);
  assert.ok(sameTab.ok, sameTab.error);
  assert.equal(new URL(sameTab.url).pathname, "/next");
  const popup = await act([{ action: "click", selector: "button" }], screenshot, 98);
  assert.ok(popup.ok, popup.error);
  assert.equal(new URL(popup.url).pathname, "/popup");
});

test("a confirm can lead straight to a prompt, with no screenshot until both are answered", async (t) => {
  const { screenshot } = await openFixture(t, 96, `<button onclick="if(confirm('Continue?')) document.title=prompt('Name?')">Go</button>`);
  const click = { action: "click", selector: "button" };
  const accept = { action: "dialog", value: "accept" };
  const opened = await act([click], screenshot, 96);
  assert.ok(opened.ok, opened.error);
  assert.deepEqual(opened.dialog, { type: "confirm", message: "Continue?" });
  assert.equal(opened.screenshotPath, "");

  const next = await act([accept], screenshot, 96);
  assert.ok(next.ok, next.error);
  assert.deepEqual(next.dialog, { type: "prompt", message: "Name?" });
  assert.equal(next.screenshotPath, "");
  assert.equal(next.screenshotError, "");

  const answered = await act([{ ...accept, text: "Ada" }], screenshot, 96);
  assert.ok(answered.ok, answered.error);
  assert.equal(answered.title, "Ada");
  assert.equal(answered.dialog, null);
  assert.equal(answered.screenshotPath, screenshot);

  const batch = await act([click, accept, { ...accept, text: "Lin" }], screenshot, 96);
  assert.ok(batch.ok, batch.error);
  assert.equal(batch.title, "Lin");
});

test("hold presses the left button for one second and releases it", async (t) => {
  const { screenshot } = await openFixture(t, 95, `<title>Waiting</title><button onpointerdown="if(event.button===0) this.start=event.timeStamp"
    onpointerup="document.title=event.timeStamp-this.start">Hold</button>`);
  const result = await act([{ action: "hold", selector: "button" }], screenshot, 95);
  assert.equal(result.ok, true, result.error);
  assert.ok(Number(result.title) >= 900 && Number(result.title) < 2000, result.title);
});

test("drag requires both a source and a drop target before touching the page", async () => {
  const screenshotPath = path.join(os.tmpdir(), "drag.png");
  for (const step of [{ toRef: "e2" }, { ref: "e1" }, { selector: "#card", toSelector: " " }]) {
    const body = { sessionId: 93, steps: [{ action: "drag", ...step }], screenshotPath };
    const response = await client.post(`${baseUrl}/browser/action`, body, { validateStatus: () => true });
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
  const observed = await observe("elements", undefined, 94);
  const ref = /button "Card" \[ref=(\w+)\]/.exec(observed.snapshot)?.[1];
  const toRef = /button "Box" \[ref=(\w+)\]/.exec(observed.snapshot)?.[1];
  assert.ok(ref && toRef, observed.snapshot);
  const first = await act([{ action: "drag", ref, toRef }], screenshot, 94);
  assert.equal(first.ok, true, first.error);
  assert.equal(first.title, "Dropped card");
  const second = await act([{ action: "drag", selector: "#handle", toSelector: "#box" }], screenshot, 94);
  assert.equal(second.ok, true, second.error);
  assert.equal(second.title, "box");
  assert.equal(second.screenshotPath, screenshot);
});

test("upload rejects invalid files before opening the page", async () => {
  for (const files of [[], "file", [123], ["relative.txt"]]) {
    const steps = [{ action: "upload", ref: "e1", files }];
    const screenshotPath = path.join(os.tmpdir(), "upload.png");
    const response = await client.post(`${baseUrl}/browser/action`, { sessionId: 91, steps, screenshotPath }, { validateStatus: () => true });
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
  const direct = await act([{ action: "upload", selector: "#media", files }], screenshot, 92);
  assert.equal(direct.ok, true, direct.error);
  assert.equal(direct.title, "one file.txt,two.txt");
  const observed = await observe("elements", undefined, 92);
  const ref = /Choose"[^\n]*\[ref=((?:f\d+)?e\d+)\]/.exec(observed.snapshot)?.[1];
  assert.ok(ref, observed.snapshot);
  const missing = await act([{ action: "upload", ref, files: [path.join(directory, "missing.txt")] }], screenshot, 92);
  assert.equal(missing.ok, false);
  assert.match(missing.error, /missing.txt/);
  const chooser = await act([{ action: "upload", ref, files: files.slice(1) }], screenshot, 92);
  assert.equal(chooser.ok, true, chooser.error);
  assert.equal(chooser.title, "two.txt");
});

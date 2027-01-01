import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import type { Dialog, Page } from "playwright-core";
import { normalizeKey, readActions } from "../src/browser/actions";
import { BrowserSession, BrowserSessionManager } from "../src/browser/session";
import { readScreenshotOptions } from "../src/browser/screenshot-service";
import { EMPTY_PAGE_SNAPSHOT } from "../src/browser/snapshot";

const previewPath = path.join(os.tmpdir(), "preview.webp");
const screenshot = readScreenshotOptions(previewPath);

interface FakePageOptions {
  gotoError?: Error;
  /** Full override, used by the queue test to observe how many navigations overlap. */
  goto?: () => Promise<void>;
  title?: () => Promise<string>;
  /** Receives the same arguments as `page.evaluate`, so a test can tell the collector from the shim. */
  evaluate?: (pageFunction?: unknown) => Promise<unknown>;
  /** Printed `locator.ariaSnapshot({ mode: "ai" })` of the page; empty for a blank document. */
  aria?: string;
  /** Refs whose element the page reports as a password field. */
  passwordRefs?: readonly string[];
  /** Selectors the fake page resolves; anything else resolves to zero matches. */
  matched?: readonly string[];
  label?: (selector: string) => string;
  html?: string;
  url?: string;
  popup?: Page;
  /** Milliseconds a click waits before opening its popup, the way a new browser window takes a moment. */
  popupDelayMs?: number;
  popupExpected?: boolean;
  /** Dialog the click opens; `answers` collects what the session answered it. */
  dialog?: { type: string; message?: string; answers?: DialogAnswer[] };
  onClick?: (signal?: AbortSignal) => void;
  onScreenshot?: (signal?: AbortSignal) => void;
  onClose?: () => void | Promise<void>;
}

/** Minimal stand-in for the agent page; only the calls the session actually makes are implemented. */
function createFakePage(options: FakePageOptions = {}): Page {
  let closed = false;
  let selector = "";
  const matches = (): boolean => options.matched === undefined || options.matched.includes(selector);
  const locator = {
    first: () => locator,
    ariaSnapshot: async () => options.aria ?? "",
    count: async () => (matches() ? 1 : 0),
    evaluate: async (_fn: unknown, click?: boolean) => {
      if (!matches()) throw new Error("element detached");
      const sensitive = options.passwordRefs?.includes(selector) ?? false;
      if (click === undefined) return sensitive;
      return { name: options.label?.(selector) ?? "", sensitive, popupExpected: click && !!options.popupExpected };
    },
    fill: async () => undefined,
    click: async ({ signal }: { signal?: AbortSignal }) => {
      options.onClick?.(signal);
      if (options.dialog) page.emit("dialog", createFakeDialog(options.dialog));
      signal?.throwIfAborted();
      const opened = options.popup;
      if (opened === undefined) return;
      const open = () => page.emit("popup", opened);
      if (options.popupDelayMs === undefined) open();
      else setTimeout(open, options.popupDelayMs);
    },
  };
  const page = Object.assign(new EventEmitter(), {
    isClosed: () => closed,
    url: () => options.url ?? "https://example.com/",
    title: options.title ?? (async () => "Example"),
    addInitScript: async () => undefined,
    goto: async () => {
      if (options.goto !== undefined) {
        await options.goto();
        return null;
      }
      if (options.gotoError !== undefined) throw options.gotoError;
      return null;
    },
    waitForLoadState: async () => undefined,
    waitForTimeout: async () => undefined,
    content: async () => options.html ?? "<html><body><p>empty</p></body></html>",
    evaluate: options.evaluate ?? (async () => []),
    locator: (value: string) => {
      selector = value;
      return locator;
    },
    screenshot: async ({ signal }: { signal?: AbortSignal }) => options.onScreenshot?.(signal),
    close: async () => {
      closed = true;
      await options.onClose?.();
    },
  });
  return page as unknown as Page;
}

type DialogAnswer = { accepted: boolean; text: string };

/** A native dialog stand-in that records the answer the session gave it. */
function createFakeDialog(spec: NonNullable<FakePageOptions["dialog"]>): Dialog {
  const dialog = {
    type: () => spec.type,
    message: () => spec.message ?? "",
    accept: async (text?: string) => { spec.answers?.push({ accepted: true, text: text ?? "" }); },
    dismiss: async () => { spec.answers?.push({ accepted: false, text: "" }); },
  };
  return dialog as unknown as Dialog;
}

test("observe elements reports page metadata and a snapshot", async () => {
  const session = new BrowserSession(async () => createFakePage());
  const result = await session.execute(readActions([{ action: "elements" }]));
  assert.equal(result.ok, true);
  assert.equal(result.url, "https://example.com/");
  assert.equal(result.title, "Example");
  assert.equal(result.snapshot, EMPTY_PAGE_SNAPSHOT);
  assert.equal(result.error, "");
  assert.equal(result.screenshotPath, "");
});

test("open does not collect a snapshot", async () => {
  let collected = 0;
  // The `__name` shim is installed with a string evaluate; only a function call is a collection.
  const page = createFakePage({ evaluate: async (pageFunction) => { if (typeof pageFunction === "function") collected += 1; return []; } });
  const session = new BrowserSession(async () => page);
  const result = await session.execute(readActions([{ action: "open", url: "https://example.com" }]));
  assert.equal(result.ok, true);
  assert.equal(result.snapshot, "");
  assert.equal(collected, 0);
});

test("open reports navigation failure without observing the page", async () => {
  const failure = new Error("net::ERR_NAME_NOT_RESOLVED");
  const session = new BrowserSession(async () => createFakePage({ gotoError: failure }));
  const result = await session.execute(readActions([{ action: "open", url: "https://nope.invalid" }]));
  assert.equal(result.ok, false);
  assert.ok(result.error.includes("open failed"));
  assert.ok(result.error.includes("net::ERR_NAME_NOT_RESOLVED"));
  assert.equal(result.snapshot, "");
});

test("a runtime failure reports progress and skips all later actions", async () => {
  let navigations = 0;
  const session = new BrowserSession(async () => createFakePage({ matched: [], goto: async () => { navigations++; } }));
  const open = { action: "open", url: "https://example.com/" };
  const result = await session.execute(readActions([open, { action: "click", ref: "e7" }, open, { action: "elements" }]));
  assert.equal(result.ok, false);
  assert.match(result.error, /click failed: ref e7 is stale/);
  assert.equal(result.summary, "open(example.com)\nclick(e7)\nopen(skipped)\nelements(skipped)");
  assert.equal(result.completedActions, 1);
  assert.equal(result.failedAction, 2);
  assert.equal(result.observation, "");
  assert.equal(navigations, 1);
});

test("execute continues a batch on a popup promoted by a click", async () => {
  let popupClicks = 0;
  let originalClosed = 0;
  const popup = createFakePage({ url: "https://popup.example/", aria: '- button "Popup" [ref=e1]', onClick: () => { popupClicks += 1; } });
  const session = new BrowserSession(async () => createFakePage({ popup, onClose: () => { originalClosed += 1; } }));
  const result = await session.execute(readActions([
    { action: "click", selector: "a[target=_blank]" },
    { action: "click", selector: "#continue" },
    { action: "elements" },
  ]));
  assert.equal(result.ok, true);
  assert.equal(result.url, "https://popup.example/");
  assert.match(result.snapshot, /Popup/);
  assert.equal(result.completedActions, 3);
  assert.equal(popupClicks, 1);
  assert.equal(originalClosed, 1);
});

test("execute waits for a popup whose window opens after the click returns", async () => {
  // Firefox creates the popup window after the click already resolved; the click must keep its
  // grace for the `popup` event instead of dropping a window that is still opening.
  const popup = createFakePage({ url: "https://popup.example/" });
  const session = new BrowserSession(async () => createFakePage({ popup, popupExpected: true, popupDelayMs: 450 }));
  const result = await session.execute(readActions([{ action: "click", selector: "a[target=_blank]" }]));
  assert.equal(result.ok, true);
  assert.equal(result.url, "https://popup.example/");
});

test("cancellation releases the session during popup grace, skipping the rest of the batch", async () => {
  const controller = new AbortController();
  let clicks = 0;
  const page = createFakePage({ popupExpected: true, aria: '- button "Go" [ref=e1]', onClick: () => { clicks++; setImmediate(() => controller.abort()); } });
  const session = new BrowserSession(async () => page);
  const click = { action: "click", selector: "a[target=_blank]" };
  const start = performance.now();
  const cancelled = session.execute(readActions([click, click]), undefined, controller.signal);
  const next = await session.execute(readActions([{ action: "elements" }]));
  assert.ok(performance.now() - start < 250);
  assert.equal((await cancelled).ok, false);
  assert.ok(next.ok);
  assert.equal(clicks, 1);
  assert.equal((page as unknown as EventEmitter).listenerCount("popup"), 0);
});

test("cancellation interrupts layout and dialog resume waits without taking a late preview", async () => {
  for (const answering of [false, true]) {
    const controller = new AbortController();
    let attempts = 0;
    const page = createFakePage({
      dialog: { type: "alert" },
      evaluate: async (fn) => {
        if (typeof fn !== "function") return;
        setImmediate(() => controller.abort());
        return new Promise<never>(() => {});
      },
      onScreenshot: () => { attempts++; },
    });
    const session = new BrowserSession(async () => page);
    if (answering) await session.execute(readActions([{ action: "click", selector: "button" }]));
    const action = answering ? { action: "dialog", value: "accept" } : { action: "screenshot" };
    const start = performance.now();
    await session.execute(readActions([action]), screenshot, controller.signal);
    assert.ok(performance.now() - start < 500);
    assert.ok(controller.signal.aborted);
    assert.equal(attempts, 0);
  }
});

test("a dialog during layout, capture or title collection is reported and remains answerable", async () => {
  for (const phase of ["layout", "capture", "title", "explicit"]) {
    const answers: DialogAnswer[] = [];
    const interrupt = () => {
      (page as unknown as EventEmitter).emit("dialog", createFakeDialog({ type: "confirm", message: phase, answers }));
      return new Promise<never>(() => {});
    };
    let shots = 0;
    const page = createFakePage({
      aria: '- button "Go" [ref=e1]',
      evaluate: async (fn) => phase === "layout" && typeof fn === "function" && !answers.length ? interrupt() : undefined,
      onScreenshot: (signal) => {
        shots++;
        if (phase === "capture" || phase === "explicit") {
          interrupt();
          signal?.throwIfAborted();
        }
      },
      title: async () => phase === "title" && !answers.length ? interrupt() : "Example",
    });
    const session = new BrowserSession(async () => page);
    const explicit = phase === "explicit";
    const result = await session.execute(readActions([{ action: explicit ? "screenshot" : "elements" }]),
      phase === "title" ? undefined : screenshot);
    assert.equal(result.ok, !explicit);
    assert.equal(result.completedActions, explicit ? 0 : 1);
    assert.equal(result.observation, explicit ? "" : "elements");
    assert.deepEqual(result.dialog, { type: "confirm", message: phase });
    assert.equal(result.screenshotPath, "");
    assert.equal(result.title, "");
    assert.equal(shots, phase === "capture" || explicit ? 1 : 0);
    const answered = await session.execute(readActions([{ action: "dialog", value: "dismiss" }]));
    assert.ok(answered.ok);
    assert.equal(answers.length, 1);
    assert.equal(answered.title, "Example");
  }
});

test("a dialog freezes the page until a step answers it", async () => {
  const answers: DialogAnswer[] = [];
  let clickSignal: AbortSignal | undefined;
  const session = new BrowserSession(async () => createFakePage({
    dialog: { type: "confirm", message: "Are you sure?", answers },
    onClick: (signal) => { clickSignal = signal; },
  }));
  const opened = await session.execute(readActions([{ action: "click", selector: "#go" }]), screenshot);
  assert.equal(opened.ok, true);
  assert.ok(clickSignal?.aborted, "the click must stop waiting as soon as the dialog opens");
  assert.deepEqual(opened.dialog, { type: "confirm", message: "Are you sure?" });
  // A frozen page has no title and cannot be shot, and the dialog is still waiting for an answer.
  assert.equal(opened.title, "");
  assert.equal(opened.screenshotPath, "");
  assert.deepEqual(answers, []);

  // Nothing but a dialog answer runs while the dialog is open.
  const refused = await session.execute(readActions([{ action: "click", selector: "#go" }]));
  assert.equal(refused.ok, false);
  assert.ok(refused.error.includes("confirm dialog"));
  assert.deepEqual(refused.dialog, { type: "confirm", message: "Are you sure?" });
  assert.ok((await session.execute(readActions([{ action: "elements" }]))).error.includes("confirm dialog"));

  const answered = await session.execute(readActions([{ action: "dialog", value: "accept" }]));
  assert.equal(answered.ok, true);
  assert.equal(answered.dialog, null);
  assert.deepEqual(answers, [{ accepted: true, text: "" }]);
});

test("a closed page cannot block its replacement with an old dialog", async () => {
  const page = createFakePage({ dialog: { type: "alert" } });
  const session = new BrowserSession(async () => page.isClosed() ? createFakePage() : page);
  const opened = await session.execute(readActions([{ action: "click", ref: "e3" }]));
  assert.equal(opened.dialog?.type, "alert");
  await page.close();
  const next = await session.execute(readActions([{ action: "open", url: "https://example.com/" }]));
  assert.ok(next.ok, next.error);
  assert.equal(next.dialog, null);
});

test("a prompt takes the step text, in the same batch as the click or a later one", async () => {
  const answers: DialogAnswer[] = [];
  const session = new BrowserSession(async () => createFakePage({ dialog: { type: "prompt", message: "Your name?", answers } }));
  const result = await session.execute(readActions([{ action: "click", selector: "#go" }, { action: "dialog", value: "accept", text: "GAI42" }]));
  assert.equal(result.ok, true);
  assert.equal(result.dialog, null);
  assert.deepEqual(answers, [{ accepted: true, text: "GAI42" }]);

  // A dialog opened by an earlier batch is answered by a later one.
  const opened = await session.execute(readActions([{ action: "click", selector: "#go" }]));
  assert.deepEqual(opened.dialog, { type: "prompt", message: "Your name?" });
  const dismissed = await session.execute(readActions([{ action: "dialog", value: "dismiss" }]));
  assert.equal(dismissed.ok, true);
  assert.equal(dismissed.dialog, null);
  assert.deepEqual(answers.at(-1), { accepted: false, text: "" });
});

test("answering when no dialog is open is an ordinary step failure", async () => {
  const session = new BrowserSession(async () => createFakePage());
  const result = await session.execute(readActions([{ action: "dialog", value: "dismiss" }]));
  assert.equal(result.ok, false);
  assert.ok(result.error.includes("no dialog is open"));
});

test("open serializes concurrent requests over the shared page", async () => {
  let running = 0;
  let peak = 0;
  const page = createFakePage({
    goto: async () => {
      running += 1;
      peak = Math.max(peak, running);
      await new Promise<void>((resolve) => setTimeout(resolve, 5));
      running -= 1;
    },
  });
  const session = new BrowserSession(async () => page);
  const requests = [1, 2, 3].map(() => session.execute(readActions([{ action: "open", url: "https://example.com" }])));
  const results = await Promise.all(requests);
  // Interleaved requests would share one page and step on each other's refs; the queue keeps them apart.
  assert.equal(peak, 1);
  assert.ok(results.every((result) => result.ok));
});

test("close releases the current page", async () => {
  let created = 0;
  let closed = 0;
  const session = new BrowserSession(async () => {
    created += 1;
    return createFakePage({
      onClose: () => { closed += 1; },
    });
  });

  await session.execute(readActions([{ action: "markdown" }]));
  await session.close();
  assert.equal(created, 1);
  assert.equal(closed, 1);
});

test("session manager gives each session its own session object", () => {
  const manager = new BrowserSessionManager();
  const first = manager.getOrCreate(10);
  const sameFirst = manager.getOrCreate(10);
  const second = manager.getOrCreate(11);
  assert.equal(first, sameFirst);
  assert.notEqual(first, second);
});

test("session manager reports a missing session instead of creating one", () => {
  const manager = new BrowserSessionManager();
  assert.throws(() => manager.get(99), { status: 400, code: "BROWSER_SESSION_NOT_FOUND", message: /start.*open/i });
});

test("session manager removes a closed session", async () => {
  const manager = new BrowserSessionManager();
  const first = manager.getOrCreate(12);
  await manager.close(12);
  const reopened = manager.getOrCreate(12);
  assert.notEqual(reopened, first);
});

test("open truncates a Playwright call log out of the error message", async () => {
  const failure = new Error("element is not visible\nCall log:\n  - waiting for locator(\"a\")");
  const session = new BrowserSession(async () => createFakePage({ gotoError: failure }));
  const result = await session.execute(readActions([{ action: "open", url: "https://example.com" }]));
  assert.equal(result.error, "open failed: element is not visible");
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

test("observe markdown returns the live page text", async () => {
  const page = createFakePage({
    html: "<html><head><title>Doc</title></head><body><article><h1>Heading</h1><p>readable body text that is long enough to keep</p></article></body></html>",
  });
  const session = new BrowserSession(async () => page);
  const result = await session.execute(readActions([{ action: "markdown" }]));
  assert.equal(result.ok, true);
  assert.ok(result.markdown.includes("readable body text"));
  assert.equal(result.snapshot, "");
});

test("open leaves markdown empty", async () => {
  const session = new BrowserSession(async () => createFakePage());
  const result = await session.execute(readActions([{ action: "open", url: "https://example.com" }]));
  assert.equal(result.markdown, "");
});

test("observe elements prints the interactive part of the aria snapshot", async () => {
  const aria = [
    "- generic [ref=e1]:",
    '- main "Docs" [ref=e2]:',
    '  - link "Learn more" [ref=e3] [cursor=pointer]:',
    "    - /url: /more",
    '  - heading "Title" [level=1] [ref=e4]',
    "  - paragraph [ref=e5]: Prose that markdown is for.",
  ].join("\n");
  const page = createFakePage({ aria });
  const session = new BrowserSession(async () => page);
  const result = await session.execute(readActions([{ action: "elements" }]));
  assert.equal(result.ok, true);
  assert.equal(
    result.snapshot,
    ['- main "Docs" [ref=e2]:', '  - link "Learn more" [ref=e3] [cursor=pointer]:', "    - /url: /more"].join("\n"),
  );
});

test("observe elements reports a page without interactive elements", async () => {
  const page = createFakePage({ aria: ['- main [ref=e1]:', '  - paragraph [ref=e2]: Only prose here.'].join("\n") });
  const session = new BrowserSession(async () => page);
  const result = await session.execute(readActions([{ action: "elements" }]));
  assert.equal(result.snapshot, EMPTY_PAGE_SNAPSHOT);
});

test("observe elements never echoes a typed password", async () => {
  const page = createFakePage({
    aria: ['- main [ref=e1]:', '  - textbox "Email" [ref=e2]: a@b.com', '  - textbox "Password" [ref=e3]: hunter2'].join("\n"),
    matched: ["aria-ref=e2", "aria-ref=e3"],
    passwordRefs: ["aria-ref=e3"],
  });
  const session = new BrowserSession(async () => page);
  const result = await session.execute(readActions([{ action: "elements" }]));
  assert.equal(result.snapshot, ['- main [ref=e1]:', '  - textbox "Email" [ref=e2]: a@b.com', '  - textbox "Password" [ref=e3]: ••••'].join("\n"));
  assert.ok(!result.snapshot.includes("hunter2"));
});

test("observe masks a filled field if it disappears before its type can be checked", async () => {
  const page = createFakePage({ aria: '- textbox "Account" [ref=e2]: sensitive', matched: [] });
  const result = await new BrowserSession(async () => page).execute(readActions([{ action: "elements" }]));
  assert.equal(result.snapshot, '- textbox "Account" [ref=e2]: ••••');
});

test("type shows the full input with literal line escapes unless the field is sensitive or unknown", async () => {
  const page = createFakePage({
    passwordRefs: ["#pw"],
    label: (selector) => {
      if (selector === "#unknown") throw new Error("inspection failed");
      return selector === "#pw" ? "Password" : "";
    },
  });
  const text = "  first  line\r\n" + "第二行".repeat(50) + "  ";
  const result = await new BrowserSession(async () => page).execute(readActions([
    { action: "type", selector: "textarea", text },
    { action: "type", selector: "#pw", text: "hidden" },
    { action: "type", selector: "#unknown", text: "also hidden" },
  ]));
  assert.ok(result.ok, result.error);
  assert.equal(result.summary, "type(  first  line\\r\\n" + "第二行".repeat(50) + "  )\ntype(Password, ••••)\ntype");
});

test("a failed label lookup still follows delayed popups without exposing selectors", async () => {
  let clicks = 0;
  const popup = createFakePage({ url: "https://popup.example/", onClick: () => { clicks++; } });
  const page = createFakePage({
    popup, popupDelayMs: 450,
    label: () => { throw new Error("label unavailable"); },
    onClick: () => { clicks++; },
  });
  const result = await new BrowserSession(async () => page).execute(readActions([
    { action: "click", ref: "e1" }, { action: "click", selector: "#private" },
  ]));
  assert.ok(result.ok, result.error);
  assert.equal(clicks, 2);
  assert.equal(result.url, "https://popup.example/");
  assert.equal(result.summary, "click(e1)\nclick");
});

test("execute resolves a ref through the aria-ref selector", async () => {
  let clicks = 0;
  const page = createFakePage({ matched: ["aria-ref=e7"], label: () => "Sign in", onClick: () => { clicks += 1; } });
  const session = new BrowserSession(async () => page);
  const result = await session.execute(readActions([{ action: "click", ref: "e7" }]));
  assert.equal(result.ok, true);
  assert.equal(result.summary, "click(Sign in)");
  assert.equal(clicks, 1);
});

test("execute reports a stale ref instead of clicking something else", async () => {
  let clicks = 0;
  const page = createFakePage({ matched: ["button"], onClick: () => { clicks += 1; } });
  const session = new BrowserSession(async () => page);
  const result = await session.execute(readActions([{ action: "click", ref: "e7", selector: "button" }]));
  assert.equal(result.ok, false);
  assert.equal(result.error, "click failed: ref e7 is stale: the page changed since the last snapshot, use elements to refresh refs");
  assert.equal(clicks, 0);
});

test("observe elements prints a same-origin link as its path", async () => {
  const page = createFakePage({
    aria: ['- main [ref=e1]:', '  - link "Next" [ref=e2] [cursor=pointer]:', "    - /url: https://example.com/next?x=1", '  - link "Other" [ref=e3] [cursor=pointer]:', "    - /url: https://other.example/docs"].join("\n"),
  });
  const session = new BrowserSession(async () => page);
  const result = await session.execute(readActions([{ action: "elements" }]));
  assert.equal(
    result.snapshot,
    ['- main [ref=e1]:', '  - link "Next" [ref=e2] [cursor=pointer]:', "    - /url: /next?x=1", '  - link "Other" [ref=e3] [cursor=pointer]:', "    - /url: https://other.example/docs"].join("\n"),
  );
});

test("one screenshot per batch, only explicit screenshots are model observations", async () => {
  let shots = 0;
  const session = new BrowserSession(async () => createFakePage({ onScreenshot: () => { shots++; } }));
  const open = { action: "open", url: "https://example.com/" };
  const opened = await session.execute(readActions([open]), screenshot);
  assert.equal(opened.observation, "");
  assert.equal(shots, 0);
  for (const action of ["elements", "markdown", "screenshot"]) {
    const before: number = shots;
    const result = await session.execute(readActions([open, { action }]), screenshot);
    assert.ok(result.ok, result.error);
    assert.equal(result.observation, action);
    assert.equal(result.completedActions, 2);
    assert.equal(result.failedAction, 0);
    assert.equal(result.screenshotPath, previewPath);
    assert.equal(shots, before + 1);
  }
});

test("preview errors are nonfatal, an explicit screenshot failure is reported once", async () => {
  let attempts = 0;
  const session = new BrowserSession(async () => createFakePage({ onScreenshot: () => { attempts++; throw new Error("capture refused"); } }));
  const preview = await session.execute(readActions([{ action: "elements" }]), screenshot);
  assert.ok(preview.ok);
  assert.equal(preview.screenshotError, "capture refused");
  assert.equal(preview.observation, "elements");
  const explicit = await session.execute(readActions([{ action: "screenshot" }]), screenshot);
  assert.equal(explicit.ok, false);
  assert.equal(explicit.completedActions, 0);
  assert.equal(explicit.failedAction, 1);
  assert.equal(explicit.observation, "");
  assert.equal(attempts, 2);
});

test("an aborted queued batch never acquires a page, and cancellation skips the next action", async () => {
  const controller = new AbortController();
  let pages = 0;
  let navigations = 0;
  const session = new BrowserSession(async () => {
    pages++;
    return createFakePage({ goto: async () => { navigations++; controller.abort(); } });
  });
  const open = { action: "open", url: "https://example.com/" };
  const cancelled = await session.execute(readActions([open]), undefined, AbortSignal.abort());
  assert.equal(cancelled.ok, false);
  assert.equal(pages, 0);
  const result = await session.execute(readActions([open, open]), undefined, controller.signal);
  assert.equal(result.ok, false);
  assert.equal(result.completedActions, 1);
  assert.equal(navigations, 1);
});

test("an unexpected error in one batch does not block the next batch", async (t) => {
  const page = createFakePage();
  const url = t.mock.method(page, "url");
  url.mock.mockImplementationOnce(() => { throw new Error("page disappeared"); });
  const session = new BrowserSession(async () => page);
  const actions = readActions([{ action: "open", url: "https://example.com/" }]);
  const first = session.execute(actions);
  const second = session.execute(actions);
  await assert.rejects(first, /page disappeared/);
  assert.equal((await second).url, "https://example.com/");
});

test("concurrent batches keep their own final observation", async () => {
  const order: string[] = [];
  const page = createFakePage({ goto: async () => { order.push("open"); }, onScreenshot: () => order.push("shot") });
  const session = new BrowserSession(async () => page);
  const batch = readActions([{ action: "open", url: "https://example.com/" }, { action: "screenshot" }]);
  await Promise.all([1, 2].map(() => session.execute(batch, screenshot)));
  assert.deepEqual(order, ["open", "shot", "open", "shot"]);
});

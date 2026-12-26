import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import { test } from "node:test";
import type { Dialog, Page } from "playwright-core";
import { BrowserSession, normalizeKey } from "../src/services/browser/browser-session";
import { BrowserSessionManager } from "../src/services/browser/browser-session-manager";
import type { BrowserStep } from "../src/services/browser/browser-types";
import { EMPTY_PAGE_SNAPSHOT } from "../src/services/browser/snapshot";

interface FakePageOptions {
  gotoError?: Error;
  /** Full override, used by the queue test to observe how many navigations overlap. */
  goto?: () => Promise<void>;
  /** Receives the same arguments as `page.evaluate`, so a test can tell the collector from the shim. */
  evaluate?: (pageFunction?: unknown) => Promise<unknown>;
  /** Printed `locator.ariaSnapshot({ mode: "ai" })` of the page; empty for a blank document. */
  aria?: string;
  /** Refs whose element the page reports as a password field. */
  passwordRefs?: readonly string[];
  /** Selectors the fake page resolves; anything else resolves to zero matches. */
  matched?: readonly string[];
  html?: string;
  url?: string;
  popup?: Page;
  /** Milliseconds a click waits before opening its popup, the way a new browser window takes a moment. */
  popupDelayMs?: number;
  /** Dialog the click opens; `answers` collects what the session answered it. */
  dialog?: { type: string; message?: string; answers?: DialogAnswer[] };
  onClick?: (signal?: AbortSignal) => void;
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
    evaluate: async () => {
      if (!matches()) throw new Error("element detached");
      return options.passwordRefs?.includes(selector) ?? false;
    },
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
    title: async () => "Example",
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

function step(action: BrowserStep["action"], extra: Partial<BrowserStep> = {}): BrowserStep {
  return { action, ...extra };
}

test("observe elements reports page metadata and a snapshot", async () => {
  const session = new BrowserSession(async () => createFakePage());
  const result = await session.observe("elements");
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
  const result = await session.open("https://example.com");
  assert.equal(result.ok, true);
  assert.equal(result.snapshot, "");
  assert.equal(collected, 0);
});

test("open reports navigation failure without observing the page", async () => {
  const failure = new Error("net::ERR_NAME_NOT_RESOLVED");
  const session = new BrowserSession(async () => createFakePage({ gotoError: failure }));
  const result = await session.open("https://nope.invalid");
  assert.equal(result.ok, false);
  assert.ok(result.error.includes("open failed"));
  assert.ok(result.error.includes("net::ERR_NAME_NOT_RESOLVED"));
  assert.equal(result.snapshot, "");
});

test("open rejects a non-http url as a result failure instead of a crash", async () => {
  const session = new BrowserSession(async () => createFakePage());
  const result = await session.open("file:///etc/passwd");
  assert.equal(result.ok, false);
  assert.ok(result.error.includes("http"));
});

test("act stops the batch at the first failing step", async () => {
  const session = new BrowserSession(async () => createFakePage());
  const result = await session.act([step("press")], "");
  assert.equal(result.ok, false);
  assert.ok(result.error.includes("press failed"));
});

test("act continues a batch on a popup promoted by a click", async () => {
  let popupClicks = 0;
  let originalClosed = 0;
  const popup = createFakePage({ url: "https://popup.example/", onClick: () => { popupClicks += 1; } });
  const session = new BrowserSession(async () => createFakePage({ popup, onClose: () => { originalClosed += 1; } }));
  const result = await session.act([
    step("click", { selector: "a[target=_blank]" }),
    step("click", { selector: "#continue" }),
  ], "");
  assert.equal(result.ok, true);
  assert.equal(result.url, "https://popup.example/");
  assert.equal(popupClicks, 1);
  assert.equal(originalClosed, 1);
});

test("act waits for a popup whose window opens after the click returns", async () => {
  // Firefox creates the popup window after the click already resolved; the click must keep its
  // grace for the `popup` event instead of dropping a window that is still opening.
  const popup = createFakePage({ url: "https://popup.example/" });
  const session = new BrowserSession(async () => createFakePage({ popup, popupDelayMs: 40 }));
  const result = await session.act([step("click", { selector: "a[target=_blank]" })], "");
  assert.equal(result.ok, true);
  assert.equal(result.url, "https://popup.example/");
});

test("a dialog freezes the page until a step answers it", async () => {
  const answers: DialogAnswer[] = [];
  let clickSignal: AbortSignal | undefined;
  const session = new BrowserSession(async () => createFakePage({
    dialog: { type: "confirm", message: "Are you sure?", answers },
    onClick: (signal) => { clickSignal = signal; },
  }));
  const opened = await session.act([step("click", { selector: "#go" })], "C:/cache/shot.webp");
  assert.equal(opened.ok, true);
  assert.ok(clickSignal?.aborted, "the click must stop waiting as soon as the dialog opens");
  assert.deepEqual(opened.dialog, { type: "confirm", message: "Are you sure?" });
  // A frozen page has no title and cannot be shot, and the dialog is still waiting for an answer.
  assert.equal(opened.title, "");
  assert.equal(opened.screenshotPath, "");
  assert.deepEqual(answers, []);

  // Nothing but a dialog answer runs while the dialog is open.
  const refused = await session.act([step("click", { selector: "#go" })], "");
  assert.equal(refused.ok, false);
  assert.ok(refused.error.includes("confirm dialog"));
  assert.deepEqual(refused.dialog, { type: "confirm", message: "Are you sure?" });
  assert.ok((await session.observe("elements")).error.includes("confirm dialog"));

  const answered = await session.act([step("dialog", { value: "accept" })], "");
  assert.equal(answered.ok, true);
  assert.equal(answered.dialog, null);
  assert.deepEqual(answers, [{ accepted: true, text: "" }]);
});

test("a closed page cannot block its replacement with an old dialog", async () => {
  const page = createFakePage({ dialog: { type: "alert" } });
  const session = new BrowserSession(async () => page.isClosed() ? createFakePage() : page);
  const opened = await session.act([step("click", { ref: "e3" })], "");
  assert.equal(opened.dialog?.type, "alert");
  await page.close();
  const next = await session.open("https://example.com/");
  assert.ok(next.ok, next.error);
  assert.equal(next.dialog, null);
});

test("a prompt takes the step text, in the same batch as the click or a later one", async () => {
  const answers: DialogAnswer[] = [];
  const session = new BrowserSession(async () => createFakePage({ dialog: { type: "prompt", message: "Your name?", answers } }));
  const result = await session.act([step("click", { selector: "#go" }), step("dialog", { value: "accept", text: "GAI42" })], "");
  assert.equal(result.ok, true);
  assert.equal(result.dialog, null);
  assert.deepEqual(answers, [{ accepted: true, text: "GAI42" }]);

  // A dialog opened by an earlier batch is answered by a later one.
  const opened = await session.act([step("click", { selector: "#go" })], "");
  assert.deepEqual(opened.dialog, { type: "prompt", message: "Your name?" });
  const dismissed = await session.act([step("dialog", { value: "dismiss" })], "");
  assert.equal(dismissed.ok, true);
  assert.equal(dismissed.dialog, null);
  assert.deepEqual(answers.at(-1), { accepted: false, text: "" });
});

test("answering when no dialog is open is an ordinary step failure", async () => {
  const session = new BrowserSession(async () => createFakePage());
  const result = await session.act([step("dialog", { value: "dismiss" })], "");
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
  const requests = [1, 2, 3].map(() => session.open("https://example.com"));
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

  await session.observe("markdown");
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
  assert.throws(() => manager.get(99), { status: 400, code: "BROWSER_SESSION_NOT_FOUND", message: /browser_open/ });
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
  const result = await session.open("https://example.com");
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
  const result = await session.observe("markdown");
  assert.equal(result.ok, true);
  assert.ok(result.markdown.includes("readable body text"));
  assert.equal(result.snapshot, "");
});

test("open leaves markdown empty", async () => {
  const session = new BrowserSession(async () => createFakePage());
  const result = await session.open("https://example.com");
  assert.equal(result.markdown, "");
});

test("observe elements prints the interactive part of the aria snapshot", async () => {
  const aria = [
    "- generic [ref=e1]:",
    '- main "Docs" [ref=e2]:',
    '  - link "Learn more" [ref=e3] [cursor=pointer]:',
    "    - /url: /more",
    '  - heading "Title" [level=1] [ref=e4]',
    "  - paragraph [ref=e5]: Prose that mode=markdown is for.",
  ].join("\n");
  const page = createFakePage({ aria });
  const session = new BrowserSession(async () => page);
  const result = await session.observe("elements");
  assert.equal(result.ok, true);
  assert.equal(
    result.snapshot,
    ['- main "Docs" [ref=e2]:', '  - link "Learn more" [ref=e3] [cursor=pointer]:', "    - /url: /more"].join("\n"),
  );
});

test("observe elements reports a page without interactive elements", async () => {
  const page = createFakePage({ aria: ['- main [ref=e1]:', '  - paragraph [ref=e2]: Only prose here.'].join("\n") });
  const session = new BrowserSession(async () => page);
  const result = await session.observe("elements");
  assert.equal(result.snapshot, EMPTY_PAGE_SNAPSHOT);
});

test("observe elements never echoes a typed password", async () => {
  const page = createFakePage({
    aria: ['- main [ref=e1]:', '  - textbox "Email" [ref=e2]: a@b.com', '  - textbox "Password" [ref=e3]: hunter2'].join("\n"),
    matched: ["aria-ref=e2", "aria-ref=e3"],
    passwordRefs: ["aria-ref=e3"],
  });
  const session = new BrowserSession(async () => page);
  const result = await session.observe("elements");
  assert.equal(result.snapshot, ['- main [ref=e1]:', '  - textbox "Email" [ref=e2]: a@b.com', '  - textbox "Password" [ref=e3]: ••••'].join("\n"));
  assert.ok(!result.snapshot.includes("hunter2"));
});

test("observe masks a filled field if it disappears before its type can be checked", async () => {
  const page = createFakePage({ aria: '- textbox "Account" [ref=e2]: sensitive', matched: [] });
  const result = await new BrowserSession(async () => page).observe("elements");
  assert.equal(result.snapshot, '- textbox "Account" [ref=e2]: ••••');
});

test("act resolves a ref through the aria-ref selector", async () => {
  let clicks = 0;
  const page = createFakePage({ matched: ["aria-ref=e7"], onClick: () => { clicks += 1; } });
  const session = new BrowserSession(async () => page);
  const result = await session.act([step("click", { ref: "e7" })], "");
  assert.equal(result.ok, true);
  assert.equal(clicks, 1);
});

test("act reports a stale ref instead of clicking something else", async () => {
  let clicks = 0;
  const page = createFakePage({ matched: [], onClick: () => { clicks += 1; } });
  const session = new BrowserSession(async () => page);
  const result = await session.act([step("click", { ref: "e7" })], "");
  assert.equal(result.ok, false);
  assert.equal(result.error, "click failed: ref e7 is stale: the page changed since the last snapshot, take a new snapshot first");
  assert.equal(clicks, 0);
});

test("observe elements prints a same-origin link as its path", async () => {
  const page = createFakePage({
    aria: ['- main [ref=e1]:', '  - link "Next" [ref=e2] [cursor=pointer]:', "    - /url: https://example.com/next?x=1", '  - link "Other" [ref=e3] [cursor=pointer]:', "    - /url: https://other.example/docs"].join("\n"),
  });
  const session = new BrowserSession(async () => page);
  const result = await session.observe("elements");
  assert.equal(
    result.snapshot,
    ['- main [ref=e1]:', '  - link "Next" [ref=e2] [cursor=pointer]:', "    - /url: /next?x=1", '  - link "Other" [ref=e3] [cursor=pointer]:', "    - /url: https://other.example/docs"].join("\n"),
  );
});

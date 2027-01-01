import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import { test } from "node:test";
import type { BrowserContext, Page } from "playwright-core";
import { BrowserService } from "../src/browser/service";

interface FakeContext {
  context: BrowserContext;
  page: Page;
  /** Simulates the browser process exiting; `emitClose` is false when the event has not arrived yet. */
  exit(emitClose?: boolean): void;
}

/** Minimal context: only the members BrowserService and BrowserWindowPool touch. */
function createContext(): FakeContext {
  const events = new EventEmitter();
  let closed = false;
  const page = {
    isClosed: () => closed,
    url: () => "about:blank",
    setDefaultNavigationTimeout: () => undefined,
    setDefaultTimeout: () => undefined,
  } as unknown as Page;
  const context = {
    isClosed: () => closed,
    pages: () => [],
    newPage: async () => page,
    on: (event: string, listener: () => void): void => {
      events.on(event, listener);
    },
    close: async (): Promise<void> => {
      if (closed) return;
      closed = true;
      events.emit("close");
    },
  } as unknown as BrowserContext;
  return {
    context,
    page,
    exit(emitClose = true) {
      closed = true;
      if (emitClose) events.emit("close");
    },
  };
}

/** Replaces the Camoufox launch so the tests never start a real browser. */
class FakeBrowserService extends BrowserService {
  launches = 0;
  failNextLaunch = false;
  readonly contexts: FakeContext[] = [];

  protected override async startBrowser(): Promise<{ context: BrowserContext; internalWindowControl: boolean }> {
    if (this.failNextLaunch) {
      this.failNextLaunch = false;
      throw new Error("profile is locked");
    }
    this.launches += 1;
    const fake = createContext();
    this.contexts.push(fake);
    return { context: fake.context, internalWindowControl: false };
  }
}

test("an unexpected browser exit relaunches the browser for the next request", async () => {
  const service = new FakeBrowserService();
  const first = await service.openPage();
  assert.equal(service.launches, 1);

  service.contexts[0].exit();

  const second = await service.openPage();
  assert.equal(service.launches, 2);
  assert.notEqual(second, first);
  assert.equal(service.isReady(), true);
});

test("a context closed before its close event still relaunches lazily", async () => {
  const service = new FakeBrowserService();
  await service.openPage();

  service.contexts[0].exit(false);
  assert.equal(service.isReady(), false);

  await service.openPage();
  assert.equal(service.launches, 2);
});

test("closing the service does not relaunch the browser", async () => {
  const service = new FakeBrowserService();
  await service.openPage();
  await service.close();
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(service.launches, 1);
  assert.equal(service.isReady(), false);
});

test("a failed relaunch is retried by the next request", async (t) => {
  t.mock.method(console, "error", () => undefined);
  const service = new FakeBrowserService();
  await service.openPage();

  service.failNextLaunch = true;
  service.internalWindowControl = true;
  service.contexts[0].exit();
  await new Promise((resolve) => setImmediate(resolve));

  assert.equal(service.internalWindowControl, false);
  assert.equal(service.isReady(), false);
  await service.openPage();
  assert.equal(service.launches, 2);
  assert.equal(service.isReady(), true);
});

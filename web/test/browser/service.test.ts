import assert from "node:assert/strict";
import { EventEmitter, once } from "node:events";
import { test } from "node:test";
import { setImmediate } from "node:timers/promises";
import type { BrowserContext, Page } from "playwright-core";
import { BrowserService, BrowserWindowPool } from "../../src/browser/service";

interface FakeContext {
  context: BrowserContext;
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
  };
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
  await setImmediate();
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
  await setImmediate();

  assert.equal(service.internalWindowControl, false);
  assert.equal(service.isReady(), false);
  await service.openPage();
  assert.equal(service.launches, 2);
  assert.equal(service.isReady(), true);
});

function windowId(page: Page): number {
  assert.ok("windowId" in page && typeof page.windowId === "number");
  return page.windowId;
}

function createPool() {
  const events = new EventEmitter();
  let created = 1;
  function tab(windowId: number, url: string) {
    let closed = false;
    return {
      windowId,
      url: () => url,
      isClosed: () => closed,
      close: async () => {
        closed = true;
        await Promise.resolve();
        events.emit("page", tab(windowId, "about:newtab"));
      },
    };
  }
  const launch = tab(1, "about:blank");
  const context = {
    pages: () => [launch],
    isClosed: () => false,
    newPage: async () => tab(++created, "about:blank"),
    async waitForEvent(event: string) {
      const [page] = await once(events, event);
      return page;
    },
  } as unknown as BrowserContext;
  return { pool: new BrowserWindowPool(context), launch, created: () => created };
}

test("simultaneous tasks own separate windows and reuse them with fresh tabs", async () => {
  const { pool, created } = createPool();
  const pages = await Promise.all([pool.acquire(), pool.acquire()]);
  assert.equal(created(), 2);
  const releasing = Promise.all(pages.map(page => pool.release(page)));
  const fresh = await Promise.all([pool.acquire(), pool.acquire()]);
  await releasing;
  assert.equal(created(), 2);
  assert.ok(pages.every((page) => page.isClosed()));
  assert.ok(fresh.every((page) => !pages.includes(page)));
  assert.deepEqual(new Set(fresh.map(windowId)), new Set([1, 2]));
});

test("a busy window stays private when a second task returns its own window", async () => {
  const { pool } = createPool();
  const busy = await pool.acquire();
  const other = await pool.acquire();
  await pool.release(other);
  const next = await pool.acquire();
  assert.equal(windowId(next), 2);
  assert.equal(busy.isClosed(), false);
});

test("closed and manually navigated windows are skipped", async () => {
  for (const closed of [true, false]) {
    const { pool, launch } = createPool();
    if (closed) await launch.close();
    else launch.url = () => "https://example.org/";
    assert.equal(windowId(await pool.acquire()), 2);
    assert.equal(launch.isClosed(), closed);
  }
});

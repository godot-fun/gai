import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import { test } from "node:test";
import type { BrowserContext } from "playwright-core";
import { BrowserWindowPool } from "../src/services/browser/browser-service";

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
    waitForEvent: (event: string) => new Promise((resolve) => events.once(event, resolve)),
  } as unknown as BrowserContext;
  return { pool: new BrowserWindowPool(context), launch, created: () => created };
}

test("simultaneous tasks own separate windows and reuse them with fresh tabs", async () => {
  const { pool, created } = createPool();
  const pages = await Promise.all([pool.acquire(), pool.acquire()]);
  assert.equal(created(), 2);
  const releasing = Promise.all(pages.map((page) => pool.release(page)));
  const fresh = await Promise.all([pool.acquire(), pool.acquire()]);
  await releasing;
  assert.equal(created(), 2);
  assert.ok(pages.every((page) => page.isClosed()));
  assert.ok(fresh.every((page) => !pages.includes(page)));
  assert.deepEqual(new Set(fresh.map((page) => Reflect.get(page, "windowId"))), new Set([1, 2]));
});

test("a busy window stays private when a second task returns its own window", async () => {
  const { pool } = createPool();
  const busy = await pool.acquire();
  const other = await pool.acquire();
  await pool.release(other);
  const next = await pool.acquire();
  assert.equal(Reflect.get(next, "windowId"), 2);
  assert.equal(busy.isClosed(), false);
});

test("closed and manually navigated windows are skipped", async () => {
  for (const closed of [true, false]) {
    const { pool, launch } = createPool();
    if (closed) await launch.close();
    else launch.url = () => "https://example.org/";
    assert.equal(Reflect.get(await pool.acquire(), "windowId"), 2);
    assert.equal(launch.isClosed(), closed);
  }
});

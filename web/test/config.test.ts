import assert from "node:assert/strict";
import { test } from "node:test";
import { config, isProxyEnabled, loadConfig } from "../src/config";

test("only true enables browser visibility on startup", () => {
  const original = process.env.BROWSER_VISIBLE;
  try {
    delete process.env.BROWSER_VISIBLE;
    assert.equal(loadConfig().browserVisible, false);
    process.env.BROWSER_VISIBLE = "false";
    assert.equal(loadConfig().browserVisible, false);
    process.env.BROWSER_VISIBLE = " TRUE ";
    assert.equal(loadConfig().browserVisible, true);
  } finally {
    if (original === undefined) delete process.env.BROWSER_VISIBLE;
    else process.env.BROWSER_VISIBLE = original;
  }
});

test("isProxyEnabled reports whether a proxy address is configured", () => {
  const originalProxy = config.proxy;
  try {
    config.proxy = "";
    assert.equal(isProxyEnabled(), false);

    config.proxy = "http://127.0.0.1:10809";
    assert.equal(isProxyEnabled(), true);
  } finally {
    config.proxy = originalProxy;
  }
});

import assert from "node:assert/strict";
import { test } from "node:test";
import { loadConfig } from "../src/config";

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

test("a command line proxy overrides the trimmed environment address", () => {
  const originalProxy = process.env.BROWSER_PROXY;
  const originalArgs = process.argv;
  try {
    process.argv = ["node", "server"];
    process.env.BROWSER_PROXY = "   ";
    assert.equal(loadConfig().proxy, "");
    process.env.BROWSER_PROXY = " http://127.0.0.1:10809 ";
    assert.equal(loadConfig().proxy, "http://127.0.0.1:10809");
    process.argv.push("--proxy-address=http://localhost:9000");
    assert.equal(loadConfig().proxy, "http://localhost:9000");
  } finally {
    process.argv = originalArgs;
    if (originalProxy === undefined) delete process.env.BROWSER_PROXY;
    else process.env.BROWSER_PROXY = originalProxy;
  }
});

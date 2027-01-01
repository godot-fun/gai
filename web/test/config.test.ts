import assert from "node:assert/strict";
import { test } from "node:test";
import { loadConfig } from "../src/config";

test("only true enables browser visibility on startup", () => {
  assert.equal(loadConfig({}).browserVisible, false);
  assert.equal(loadConfig({ BROWSER_VISIBLE: "false" }).browserVisible, false);
  assert.equal(loadConfig({ BROWSER_VISIBLE: " TRUE " }).browserVisible, true);
});

test("a command line proxy overrides the trimmed environment address", () => {
  const env = { BROWSER_PROXY: " http://127.0.0.1:10809 " };
  assert.equal(loadConfig({ BROWSER_PROXY: "   " }, []).proxy, "");
  assert.equal(loadConfig(env, []).proxy, "http://127.0.0.1:10809");
  assert.equal(loadConfig(env, ["--proxy-address="]).proxy, "http://127.0.0.1:10809");
  assert.equal(loadConfig(env, ["--proxy-address=http://localhost:9000"]).proxy, "http://localhost:9000");
});

test("port defaults to 3000 and only accepts positive integers", () => {
  assert.equal(loadConfig({ PORT: " " }).port, 3000);
  assert.equal(loadConfig({ PORT: " 8080 " }).port, 8080);
  for (const port of ["0", "-1", "3.2", "abc"]) {
    assert.throws(() => loadConfig({ PORT: port }), /PORT must be a positive integer/);
  }
});

import assert from "node:assert/strict";
import { test } from "node:test";
import { errorMessage, isBlank, isTimeoutError, parseHttpUrl, raceTimeout, sanitizeName, trimOrEmpty } from "../src/utils";

test("raceTimeout returns the result, propagates failures and times out unfinished work", async () => {
  assert.equal(await raceTimeout(Promise.resolve("ready"), 100), "ready");
  await assert.rejects(raceTimeout(Promise.reject(new Error("failed")), 100), /failed/);
  assert.equal(await raceTimeout(new Promise(() => {}), 1), undefined);
});

test("sanitizeName replaces characters rejected by tool registries", () => {
  assert.equal(sanitizeName("google.drive search/files"), "google_drive_search_files");
  assert.equal(sanitizeName("valid-Name_2"), "valid-Name_2");
});

test("isBlank accepts absent and whitespace-only values", () => {
  assert.equal(isBlank(undefined), true);
  assert.equal(isBlank(" \t\n"), true);
  assert.equal(isBlank(" value "), false);
});

test("trimOrEmpty normalizes optional strings", () => {
  assert.equal(trimOrEmpty(undefined), "");
  assert.equal(trimOrEmpty(" value \n"), "value");
});

test("errorMessage reads Errors and safely stringifies other thrown values", () => {
  assert.equal(errorMessage(new Error("broken")), "broken");
  assert.equal(errorMessage("broken"), "broken");
  assert.equal(errorMessage(null), "null");
});

test("isTimeoutError checks the error type and name", () => {
  const timeout = new Error("late");
  timeout.name = "TimeoutError";
  assert.equal(isTimeoutError(timeout), true);
  assert.equal(isTimeoutError(new Error("TimeoutError")), false);
  assert.equal(isTimeoutError("TimeoutError"), false);
});

test("parseHttpUrl accepts and normalizes absolute HTTP URLs", () => {
  assert.equal(parseHttpUrl(" HTTPS://Example.com/path ")?.href, "https://example.com/path");
});

test("parseHttpUrl rejects malformed, relative, and non-HTTP URLs", () => {
  assert.equal(parseHttpUrl("not a url"), null);
  assert.equal(parseHttpUrl("/relative"), null);
  assert.equal(parseHttpUrl("file:///tmp/data"), null);
});

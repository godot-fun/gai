import assert from "node:assert/strict";
import { test } from "node:test";
import { browserService } from "../../src/browser/service";
import { normalizeSearchResults, searchWeb } from "../../src/browser/search";

test("each search engine uses its own query options and releases the page on timeout", async (t) => {
  const page = {
    async goto() {
      throw new DOMException("slow search", "TimeoutError");
    },
  };
  const goto = t.mock.method(page, "goto");
  t.mock.method(browserService, "openPage", async () => page);
  const release = t.mock.method(browserService, "releasePage", async () => {});

  await assert.rejects(searchWeb("a b", 2, "google"), { status: 504, message: "Google search timed out" });
  await assert.rejects(searchWeb("a b", 2, "bing"), { status: 504, message: "Bing search timed out" });
  assert.deepEqual(goto.mock.calls[0].arguments, ["https://www.google.com/search?q=a+b&num=2&udm=14", { waitUntil: "load" }]);
  assert.deepEqual(goto.mock.calls[1].arguments, ["https://www.bing.com/search?q=a+b&count=2", { waitUntil: "domcontentloaded" }]);
  assert.equal(release.mock.callCount(), 2);
});

test("normalizeSearchResults keeps usable results and numbers them from one", () => {
  const results = normalizeSearchResults([
    { title: "Godot Engine", url: "https://godotengine.org/", snippet: "Free and open source" },
    { title: "Docs", url: "https://docs.godotengine.org/en/stable/", snippet: "" },
  ], 10);
  assert.deepEqual(results, [
    { position: 1, title: "Godot Engine", url: "https://godotengine.org/", snippet: "Free and open source" },
    { position: 2, title: "Docs", url: "https://docs.godotengine.org/en/stable/", snippet: "" },
  ]);
});

test("normalizeSearchResults drops blank and non-http results", () => {
  const results = normalizeSearchResults([
    { title: "", url: "https://example.com/", snippet: "" },
    { title: "   ", url: "https://example.com/blank", snippet: "" },
    { title: "no url", url: "", snippet: "" },
    { title: "relative", url: "/search?q=godot", snippet: "" },
    { title: "javascript", url: "javascript:void(0)", snippet: "" },
    { title: "kept", url: "https://example.com/", snippet: "" },
  ], 10);
  assert.deepEqual(results.map((result) => result.title), ["kept"]);
  assert.equal(results[0]?.position, 1);
});

test("normalizeSearchResults dedupes on the normalized url, not the printed href", () => {
  const results = normalizeSearchResults([
    { title: "first", url: "HTTPS://Example.com/Docs", snippet: "" },
    { title: "same target", url: "https://example.com/Docs", snippet: "" },
    { title: "another", url: "https://example.com/other", snippet: "" },
  ], 10);
  assert.deepEqual(results.map((result) => result.title), ["first", "another"]);
  assert.deepEqual(results.map((result) => result.position), [1, 2]);
});

test("normalizeSearchResults stops at the requested count", () => {
  const raw = [];
  for (let i = 0; i < 20; i++) {
    raw.push({ title: "result " + i, url: "https://example.com/" + i, snippet: "" });
  }
  const results = normalizeSearchResults(raw, 3);
  assert.equal(results.length, 3);
  assert.deepEqual(results.map((result) => result.url), ["https://example.com/0", "https://example.com/1", "https://example.com/2"]);
});

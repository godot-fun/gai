import assert from "node:assert/strict";
import { test } from "node:test";
import { MAX_SNAPSHOT_CHARS, SNAPSHOT_TRUNCATED_SUFFIX, truncateSnapshot } from "../src/services/browser/snapshot";

test("truncateSnapshot leaves a snapshot inside the budget alone", () => {
  assert.equal(truncateSnapshot("short"), "short");
  assert.equal(truncateSnapshot("- main [ref=e1]:"), "- main [ref=e1]:");
});

test("truncateSnapshot never exceeds the tool output budget", () => {
  const lines: string[] = [];
  for (let index = 0; index < 400; index += 1) lines.push(`  - link "item ${index} ${"x".repeat(120)}" [ref=e${index}]`);
  const text = truncateSnapshot(lines.join("\n"));
  assert.ok(text.length <= MAX_SNAPSHOT_CHARS + SNAPSHOT_TRUNCATED_SUFFIX.length);
  assert.ok(text.endsWith(SNAPSHOT_TRUNCATED_SUFFIX));
});

test("truncateSnapshot cuts at a line boundary", () => {
  const lines: string[] = [];
  for (let index = 0; index < 3_000; index += 1) lines.push(`- link "line ${index}"`);
  const cut = truncateSnapshot(lines.join("\n"));
  assert.ok(cut.endsWith(SNAPSHOT_TRUNCATED_SUFFIX));
  const body = cut.slice(0, -SNAPSHOT_TRUNCATED_SUFFIX.length);
  assert.ok(body.length <= MAX_SNAPSHOT_CHARS);
  assert.ok(/^- link "line \d+"$/m.test(body.split("\n").at(-1) ?? ""));
});

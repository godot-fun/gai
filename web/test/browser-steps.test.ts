import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { readSteps } from "../src/api/browser-steps";
import { BROWSER_STEP_ACTIONS } from "../src/services/browser/browser-types";

test("all actions accept their fields in a single batch", () => {
  const steps = [
    { action: "click", ref: "e1" },
    { action: "type", selector: "#name", text: "hello" },
    { action: "press", key: "Enter" },
    { action: "hover", ref: "e2" },
    { action: "hold", selector: "#hold" },
    { action: "drag", ref: "e3", toSelector: "#bin" },
    { action: "select", ref: "e4", value: "x" },
    { action: "upload", ref: "e5", files: [path.resolve("视频 1.mp4")] },
    { action: "scroll" },
    { action: "dialog", value: "accept", text: "hello" },
    { action: "back" }, { action: "forward" }, { action: "reload" },
  ];
  assert.deepEqual(readSteps(steps), steps);
  assert.deepEqual(new Set(steps.map(step => step.action)), new Set(BROWSER_STEP_ACTIONS));
});

test("normalize model fields and drop unrelated or empty values", () => {
  assert.deepEqual(readSteps([
    { action: " click ", ref: null, selector: "#go", text: "unused" },
    { action: "type", ref: "e1", text: 42 },
    { action: "press", key: " Enter ", ref: " " },
    { action: "scroll", direction: "UP", selector: "#list", amount: 100 },
    { action: "dialog", value: "DISMISS", text: null },
    { action: "reload", ref: "e2" },
  ]), [
    { action: "click", selector: "#go" },
    { action: "type", ref: "e1", text: "42" },
    { action: "press", key: "Enter" },
    { action: "scroll", direction: "up", selector: "#list" },
    { action: "dialog", value: "dismiss" },
    { action: "reload" },
  ]);
});

test("reject an invalid batch before executing even its first step", () => {
  for (const invalid of [null, "click", [], [null], ["click"]]) assert.throws(() => readSteps(invalid), /steps/);
  assert.throws(() => readSteps([{ action: "reload" }, { action: "press" }]), /steps\[1\].*key/);
  assert.throws(() => readSteps([{ action: "wait" }]), /action/);
  assert.throws(() => readSteps([{ action: "type", ref: "e1" }]), /text/);
  assert.throws(() => readSteps([{ action: "select", ref: "e1" }]), /value/);
  assert.throws(() => readSteps([{ action: "scroll", direction: "left" }]), /direction/);
  assert.throws(() => readSteps([{ action: "dialog", value: "ok" }]), /value/);
  assert.throws(() => readSteps([{ action: "drag", ref: "e1" }]), /toRef/);
  for (const action of ["hold", "hover", "click", "drag"]) assert.throws(() => readSteps([{ action }]), /ref/);
});

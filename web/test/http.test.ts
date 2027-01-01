import assert from "node:assert/strict";
import { IncomingMessage, ServerResponse } from "node:http";
import { Socket } from "node:net";
import { test } from "node:test";
import { HttpError, optionalString, requireString, sendError, sendJson } from "../src/http";

test("a timeout response ignores a late result or error", () => {
  const response = new ServerResponse(new IncomingMessage(new Socket()));
  sendError(response, new HttpError(504, "REQUEST_TIMEOUT", "Request timed out"));
  sendJson(response, 200, {});
  sendError(response, new Error("late failure"));
  assert.equal(response.statusCode, 504);
  assert.equal(response.writableEnded, true);
  assert.equal(response.destroyed, false);
});

test("requireString accepts a non-blank string", () => {
  assert.equal(requireString("value", "field"), "value");
});

test("requireString rejects missing or blank strings", () => {
  assert.throws(() => requireString(undefined, "field"), HttpError);
  assert.throws(() => requireString("   ", "field"), HttpError);
  assert.throws(() => requireString(1, "field"), HttpError);
});

test("optionalString keeps undefined and returns string values", () => {
  assert.equal(optionalString(undefined, "field"), undefined);
  assert.equal(optionalString("", "field"), "");
  assert.equal(optionalString("value", "field"), "value");
});

test("optionalString rejects non-string values", () => {
  assert.throws(() => optionalString(null, "field"), HttpError);
  assert.throws(() => optionalString(1, "field"), HttpError);
});

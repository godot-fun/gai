import path from "node:path";
import { HttpError, HttpStatus, optionalString } from "../http";
import { BROWSER_STEP_ACTIONS, type BrowserStep, type BrowserStepAction } from "../services/browser/browser-types";
import { isOneOf } from "../utils";

interface StepRule {
  fields: readonly ("ref" | "selector" | "toRef" | "toSelector" | "text" | "key" | "value")[];
  required?: "text" | "key" | "value";
  needsTarget?: boolean;
}

/** Accepted string fields. Files, direction and dialog answers have extra checks below. */
const TARGET = ["ref", "selector"] as const;
const STEP_RULES: Record<BrowserStepAction, StepRule> = {
  click: { fields: TARGET, needsTarget: true },
  type: { fields: [...TARGET, "text"], needsTarget: true, required: "text" },
  press: { fields: [...TARGET, "key"], required: "key" },
  hover: { fields: TARGET, needsTarget: true },
  hold: { fields: TARGET, needsTarget: true },
  drag: { fields: [...TARGET, "toRef", "toSelector"], needsTarget: true },
  select: { fields: [...TARGET, "value"], needsTarget: true, required: "value" },
  upload: { fields: TARGET, needsTarget: true },
  scroll: { fields: TARGET },
  dialog: { fields: ["value", "text"] },
  back: { fields: [] },
  forward: { fields: [] },
  reload: { fields: [] },
};

export function readSteps(value: unknown): BrowserStep[] {
  if (!Array.isArray(value) || value.length === 0) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", "steps must be a non-empty array");
  }
  return value.map(readStep);
}

function readStep(value: unknown, index: number): BrowserStep {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}] must be an object`);
  }
  const step = value as Record<string, unknown>;
  const action = typeof step.action === "string" ? step.action.trim() : step.action;
  if (!isOneOf(action, BROWSER_STEP_ACTIONS)) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_ACTION", `steps[${index}].action must be one of: ${BROWSER_STEP_ACTIONS.join(", ")}`);
  }
  const parsed: BrowserStep = { action };
  const { fields, required, needsTarget } = STEP_RULES[action];
  for (const field of fields) {
    const input = step[field];
    if (input == null) continue;
    const raw = typeof input === "number" || typeof input === "boolean" ? String(input) : input;
    const text = optionalString(raw, `steps[${index}].${field}`)?.trim();
    if (text) parsed[field] = text;
  }
  if (action === "upload") {
    const files = step.files;
    if (!Array.isArray(files) || !files.length || !files.every((file) => typeof file === "string" && path.isAbsolute(file) && !file.includes("\0"))) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}].files must be a non-empty array of absolute local paths`);
    }
    parsed.files = files;
  }
  if (action === "scroll") {
    const direction = optionalString(step.direction ?? undefined, `steps[${index}].direction`)?.trim().toLowerCase();
    if (direction === "up" || direction === "down") parsed.direction = direction;
    else if (direction) throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}].direction must be up or down`);
  }
  if (action === "dialog") {
    parsed.value = parsed.value?.toLowerCase();
    if (parsed.value !== "accept" && parsed.value !== "dismiss") {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}].value must be accept or dismiss`);
    }
  }

  if (required && !parsed[required]) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}] ${action} needs a non-empty ${required}`);
  }
  if (needsTarget && !parsed.ref && !parsed.selector) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}] ${action} needs a ref from the last snapshot, or a selector`);
  }
  if (action === "drag" && !parsed.toRef && !parsed.toSelector) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_REQUEST", `steps[${index}] drag needs a drop target (toRef or toSelector)`);
  }
  return parsed;
}

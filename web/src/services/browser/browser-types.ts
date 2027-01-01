import type { Page } from "playwright-core";

export interface ActionContext {
  page: Page;
  timeout: number;
  signal: AbortSignal;
  dialogSignal: AbortSignal;
  result: BrowserResult;
  capture(): Promise<void>;
  adoptPopup(popup: Page): Promise<void>;
  answerDialog(accept: boolean, text: string): Promise<void>;
}

export type BrowserObservation = "elements" | "markdown" | "screenshot";

/** The native dialog (`alert`, `confirm`, `prompt`) the page is blocked on, if any. */
export interface BrowserDialog {
  type: string;
  message: string;
}

export interface BrowserResult {
  ok: boolean;
  /** One line per requested action. Steps after a failure are marked skipped. */
  summary: string;
  completedActions: number;
  /** One-based action number, or zero when the batch succeeded. */
  failedAction: number;
  /** Only a successfully completed observation is reported, never an automatic preview. */
  observation: BrowserObservation | "";
  url: string;
  title: string;
  error: string;
  snapshot: string;
  /** Readable Markdown of the live page; only a `markdown` observation fills it. */
  markdown: string;
  /**
   * The dialog the page is blocked on, `null` when none is open. While it is open the page takes
   * no step of its own, holds no fresh title, and cannot be shot: only a `dialog` step runs.
   */
  dialog: BrowserDialog | null;
  /** One final preview, also used for an explicit screenshot. */
  screenshotPath: string;
  screenshotError: string;
}

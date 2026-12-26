/** Supported mutations. Navigation and observation use separate operations. */
export const BROWSER_STEP_ACTIONS = ["click", "type", "press", "hover", "hold", "drag", "select", "upload", "scroll", "dialog", "back", "forward", "reload"] as const;
export type BrowserStepAction = (typeof BROWSER_STEP_ACTIONS)[number];

export const BROWSER_OBSERVE_MODES = ["elements", "markdown", "screenshot"] as const;
export type BrowserObserveMode = (typeof BROWSER_OBSERVE_MODES)[number];

export interface BrowserStep {
  action: BrowserStepAction;
  /** Handle printed by a previous snapshot, e.g. `e12`. */
  ref?: string;
  /** Playwright selector; used when `ref` is absent. */
  selector?: string;
  /** Drop target for `drag`. The source uses the usual `ref` or `selector`. */
  toRef?: string;
  toSelector?: string;
  text?: string;
  key?: string;
  /** `select` option value, or the `dialog` answer: `accept` or `dismiss`. */
  value?: string;
  files?: string[];
  direction?: "up" | "down";
}

/** The native dialog (`alert`, `confirm`, `prompt`) the page is blocked on, if any. */
export interface BrowserDialog {
  type: string;
  message: string;
}

export interface BrowserResult {
  ok: boolean;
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
  /** Path of the captured screenshot, whenever the request supplied one. */
  screenshotPath: string;
  screenshotError: string;
}

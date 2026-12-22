/** Supported mutations. Navigation and observation use separate operations. */
export const BROWSER_STEP_ACTIONS = ["click", "type", "press", "hover", "select", "upload", "scroll", "back", "forward", "reload"] as const;
export type BrowserStepAction = (typeof BROWSER_STEP_ACTIONS)[number];

export const BROWSER_OBSERVE_MODES = ["elements", "markdown", "screenshot"] as const;
export type BrowserObserveMode = (typeof BROWSER_OBSERVE_MODES)[number];

export interface BrowserStep {
  action: BrowserStepAction;
  /** Handle printed by a previous snapshot, e.g. `e12`. */
  ref?: string;
  /** Playwright selector; used when `ref` is absent. */
  selector?: string;
  text?: string;
  key?: string;
  value?: string;
  files?: string[];
  direction?: "up" | "down";
}

export interface BrowserResult {
  ok: boolean;
  url: string;
  title: string;
  error: string;
  snapshot: string;
  /** Readable Markdown of the live page; only a `markdown` observation fills it. */
  markdown: string;
  /** Path of the captured screenshot, whenever the request supplied one. */
  screenshotPath: string;
  screenshotError: string;
}

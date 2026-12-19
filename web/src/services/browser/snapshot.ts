/**
 * Model-facing text of a page snapshot.
 *
 * The snapshot is Playwright's aria snapshot YAML ([module aria.ts]); this module keeps it inside the
 * budget the agent uses for other tool output.
 */

/** Keeps a snapshot inside the budget the agent uses for other tool output. */
export const MAX_SNAPSHOT_CHARS = 24_000;
export const SNAPSHOT_TRUNCATED_SUFFIX = "\n... (snapshot truncated: use mode=markdown, or open a narrower page)";

/** Stands in for a page that exposed no interactive element at all. */
export const EMPTY_PAGE_SNAPSHOT = "(page has no interactive elements; use mode=markdown to read its text)";

/** Cuts at a line boundary so a truncated snapshot never shows half a node, and reports that it was cut. */
export function truncateSnapshot(text: string): string {
  if (text.length <= MAX_SNAPSHOT_CHARS) return text;
  const cut = text.lastIndexOf("\n", MAX_SNAPSHOT_CHARS - SNAPSHOT_TRUNCATED_SUFFIX.length);
  const body = cut > 0 ? text.slice(0, cut) : text.slice(0, MAX_SNAPSHOT_CHARS - SNAPSHOT_TRUNCATED_SUFFIX.length);
  return `${body}${SNAPSHOT_TRUNCATED_SUFFIX}`;
}

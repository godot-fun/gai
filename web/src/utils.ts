// ---------------------------------------------------------------------------------------------------------------------
// Async

/** Returns the task result, or undefined on timeout. The task can still finish on its own. */
export async function raceTimeout<T>(task: Promise<T>, timeoutMs: number, signal?: AbortSignal): Promise<T | undefined> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  const stop = Promise.withResolvers<undefined>();
  const abort = (): void => stop.reject(signal?.reason);
  try {
    timer = setTimeout(() => stop.resolve(undefined), timeoutMs);
    if (signal?.aborted) abort();
    else signal?.addEventListener("abort", abort, { once: true });
    return await Promise.race([task, stop.promise]);
  } finally {
    clearTimeout(timer);
    signal?.removeEventListener("abort", abort);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Strings

/** Replaces characters outside `[A-Za-z0-9_-]` so a name is safe for tool registries. */
export function sanitizeName(value: string): string {
  return value.replace(/[^a-zA-Z0-9_-]/g, "_");
}

/** Trims an optional string and turns an absent value into an empty string. */
export function trimOrEmpty(value: string | undefined): string {
  return value?.trim() ?? "";
}

/** A value is blank when it is absent or contains only whitespace. */
export function isBlank(value: string | undefined): boolean {
  return trimOrEmpty(value) === "";
}

/** Narrows an unknown value to one of the strings in a readonly list. */
export function isOneOf<T extends string>(value: unknown, values: readonly T[]): value is T {
  return typeof value === "string" && values.includes(value as T);
}

// ---------------------------------------------------------------------------------------------------------------------
// Errors

/** Returns the useful message of an Error and a safe string for any other thrown value. */
export function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

/** Checks an Error name without assuming the caught value is an Error. */
export function isErrorNamed(error: unknown, name: string): boolean {
  return error instanceof Error && error.name === name;
}

// ---------------------------------------------------------------------------------------------------------------------
// URLs

/** Parses an absolute HTTP(S) URL, returning null for malformed or unsupported URLs. */
export function parseHttpUrl(raw: string): URL | null {
  try {
    const url = new URL(raw.trim());
    return url.protocol === "http:" || url.protocol === "https:" ? url : null;
  } catch {
    return null;
  }
}

/** Parses an absolute HTTP(S) URL and throws when the value is invalid. */
export function requireHttpUrl(raw: string): URL {
  const url = parseHttpUrl(raw);
  if (url === null) throw new Error(`url must be an absolute http or https URL, got: ${raw}`);
  return url;
}

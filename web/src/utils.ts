// ---------------------------------------------------------------------------------------------------------------------
// Async

/** Returns the task result, or undefined on timeout. The task can still finish on its own. */
export async function raceTimeout<T>(task: Promise<T>, timeoutMs: number, signal?: AbortSignal): Promise<T | undefined> {
  const stop = Promise.withResolvers<undefined>();
  const abort = (): void => stop.reject(signal?.reason);
  const timer = setTimeout(() => stop.resolve(undefined), timeoutMs);
  try {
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

// ---------------------------------------------------------------------------------------------------------------------
// Errors

/** Returns the useful message of an Error and a safe string for any other thrown value. */
export function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

/** Node file operations identify errors by code, such as ENOENT or EEXIST. */
export function hasErrorCode(error: unknown, code: string): boolean {
  return error instanceof Error && "code" in error && error.code === code;
}

export function isTimeoutError(error: unknown): boolean {
  return error instanceof Error && error.name === "TimeoutError";
}

// ---------------------------------------------------------------------------------------------------------------------
// URLs

/** Parses an absolute HTTP(S) URL, returning null for malformed or unsupported URLs. */
export function parseHttpUrl(raw: string): URL | null {
  const url = URL.parse(raw.trim());
  if (!url || (url.protocol !== "http:" && url.protocol !== "https:")) return null;
  return url;
}

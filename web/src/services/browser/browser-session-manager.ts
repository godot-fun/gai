import { HttpError, HttpStatus } from "../../http";
import { BrowserSession } from "./browser-session";

/**
 * Owns one isolated browser page per active agent run, keyed by session ID.
 *
 * A BrowserSession still serializes its own operations, but sessions do not share a Page. The
 * manager keeps the session itself lazy, so creating a session does not open a browser tab until
 * the first browser operation needs one.
 */
export class BrowserSessionManager {
  private readonly sessions: Map<number, BrowserSession> = new Map();

  get(sessionId: number): BrowserSession {
    const session = this.sessions.get(sessionId);
    if (session === undefined) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "BROWSER_SESSION_NOT_FOUND", "No page is open in this session. Start the actions array with open.");
    }
    return session;
  }

  /** Returns the existing session or creates it without opening a page yet. */
  getOrCreate(sessionId: number): BrowserSession {
    const existing = this.sessions.get(sessionId);
    if (existing !== undefined) return existing;

    const session = new BrowserSession();
    this.sessions.set(sessionId, session);
    return session;
  }

  async close(sessionId: number): Promise<void> {
    const session = this.sessions.get(sessionId);
    if (session === undefined) return;
    this.sessions.delete(sessionId);
    await session.close();
  }

  async closeAll(): Promise<void> {
    const sessions = [...this.sessions.values()];
    this.sessions.clear();
    await Promise.all(sessions.map((session) => session.close()));
  }
}

export const browserSessionManager = new BrowserSessionManager();

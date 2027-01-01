import type { Server } from "node:http";
import { browserService } from "./services/browser/browser-service";
import { browserSessionManager } from "./services/browser/browser-session-manager";
import { mcpService } from "./services/mcp-service";
import { videoService } from "./services/video/video-service";

/** Stop accepting connections and let Node finish sending any outstanding responses. */
export async function shutdown(server: Server, reason: string): Promise<void> {
  if (!server.listening) return;
  console.log(`Received ${reason}; shutting down...`);
  server.close();
  try {
    await Promise.all([
      videoService.close(),
      browserSessionManager.closeAll(),
      browserService.close(),
      mcpService.close(),
    ]);
  } catch (error) {
    console.error("Shutdown failed", error);
    process.exitCode = 1;
  }
}

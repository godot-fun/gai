import { once } from "node:events";
import type { Server } from "node:http";
import { animationService } from "./services/animation-service";
import { browserService } from "./services/browser/browser-service";
import { browserSessionManager } from "./services/browser/browser-session-manager";
import { mcpService } from "./services/mcp-service";
import { videoService } from "./services/video/video-service";

export async function closeChildren(): Promise<void> {
  await Promise.all([
    videoService.close(),
    browserSessionManager.closeAll(),
    browserService.close(),
    mcpService.close(),
  ]);
}

export async function shutdown(server: Server, reason: string): Promise<void> {
  if (!server.listening) return;
  console.log(`Received ${reason}; shutting down...`);
  server.close();
  try {
    await Promise.all([once(server, "close"), animationService.close(), closeChildren()]);
  } catch (error) {
    console.error("Shutdown failed", error);
    process.exitCode = 1;
  }
}

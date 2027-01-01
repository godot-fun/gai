import { once } from "node:events";
import { createApiServer, endpoints } from "./api/index";
import { config } from "./config";
import { browserService } from "./services/browser/browser-service";
import { showBrowserWindow } from "./services/browser/window-controller";
import { shutdown } from "./shutdown";

async function main(): Promise<void> {
  console.log("Starting Camoufox...");
  await browserService.start();
  // Keep the temporary GPU probe hidden. Relaunches keep the user's last toggle.
  if (browserService.internalWindowControl && config.browserVisible) showBrowserWindow();

  const server = createApiServer();
  server.listen(config.port, config.host);
  await once(server, "listening");

  // During startup and on a second Ctrl+C, keep the default force-quit behavior.
  process.once("SIGINT", () => shutdown(server, "SIGINT"));
  process.once("SIGTERM", () => shutdown(server, "SIGTERM"));

  console.log("Supported endpoints:");
  for (const endpoint of endpoints) console.log(`  ${endpoint}`);
  console.log(`Web server listening at http://${config.host}:${config.port}`);
}

try {
  await main();
} catch (error) {
  console.error("Server startup failed", error);
  await browserService.close();
  process.exitCode = 1;
}

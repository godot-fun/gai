import path from "node:path";
import dotenv from "dotenv";
import { ProxyAgent, setGlobalDispatcher } from "undici";
import { trimOrEmpty } from "./utils";

// Windows already sets LOCALAPPDATA; override so .env can replace it before camoufox loads.
dotenv.config({ override: true });

const localAppData = trimOrEmpty(process.env.LOCALAPPDATA);
if (localAppData) {
  const absolute = path.resolve(localAppData);
  process.env.LOCALAPPDATA = absolute;
  if (process.platform !== "win32" && process.platform !== "darwin") {
    process.env.XDG_CACHE_HOME = absolute;
  }
  console.log(`Camoufox LOCALAPPDATA:[${absolute}]`);
}

/** Keep the server deadline in sync with the agent that waits for the reply. */
export const REQUEST_TIMEOUT_MS = 60_000;

/** A page load or `goto` gets half the budget, so one slow site cannot spend the whole call. */
export const NAVIGATION_TIMEOUT_MS = REQUEST_TIMEOUT_MS / 2;

function readPort(raw?: string): number {
  const port = Number(trimOrEmpty(raw) || "3000");
  if (!Number.isSafeInteger(port) || port <= 0) throw new Error("PORT must be a positive integer");
  return port;
}

function readProxy(args: string[], fallback?: string): string {
  const prefix = "--proxy-address=";
  for (const arg of args) {
    if (arg.startsWith(prefix)) return arg.slice(prefix.length).trim() || trimOrEmpty(fallback);
  }
  return trimOrEmpty(fallback);
}

export function loadConfig(env = process.env, args = process.argv) {
  return {
    host: trimOrEmpty(env.HOST) || "127.0.0.1",
    port: readPort(env.PORT),
    userDataDir: trimOrEmpty(env.CAMOUFOX_USER_DATA_DIR) || "./.user_data",
    browserVisible: trimOrEmpty(env.BROWSER_VISIBLE).toLowerCase() === "true",
    proxy: readProxy(args, env.BROWSER_PROXY),
    mcpConfigPath: trimOrEmpty(env.MCP_CONFIG_PATH) || "mcp.json",
  };
}

export const config = loadConfig();

// Route downloads (the Camoufox browser binary) through the configured proxy as well.
if (config.proxy) {
  setGlobalDispatcher(new ProxyAgent(config.proxy));
  console.log(`Proxy enabled address:[${config.proxy}]`);
  console.log(`Working path:[${process.cwd()}]`);
}

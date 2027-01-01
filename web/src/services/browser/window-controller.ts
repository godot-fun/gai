import { createHash } from "node:crypto";
import { copyFileSync, existsSync, linkSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import { basename, dirname, isAbsolute, join, relative, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { ensureCamoufoxInstalled, launchPath } from "camoufox/dist/pkgman.js";

const webRoot = fileURLToPath(new URL("../../../", import.meta.url));
const cache = join(webRoot, ".cache");
const flag = join(cache, `browser-${process.pid}.visible`);
const script = new URL("./window-controller.cfg", import.meta.url);
let initialized = false;

export function showBrowserWindow(): void {
  writeFileSync(flag, "");
}

// Never write through a hard link to the vendor config. Other, immutable distribution
// files (notably the 2 GB font bundle) can share disk space with the installed build.
function mirror(source: string, target: string, root = true): void {
  for (const entry of readdirSync(source, { withFileTypes: true })) {
    if (root && entry.name.toLowerCase() === "camoufox.cfg") continue;
    const from = join(source, entry.name);
    const to = join(target, entry.name);
    if (entry.isDirectory()) {
      mkdirSync(to);
      mirror(from, to, false);
    } else if (entry.isFile()) {
      try {
        linkSync(from, to);
      } catch {
        copyFileSync(from, to);
      }
    } else {
      throw new Error(`Unsupported Camoufox distribution entry: ${from}`);
    }
  }
}

/** Publish a complete private build atomically. Never patch the user's Camoufox install. */
export function prepareBrowser(executable: string, root: string, controller: string): string {
  const source = dirname(executable);
  const location = relative(source, root);
  if (!isAbsolute(location) && location !== ".." && !location.startsWith(".." + sep)) {
    throw new Error("Camoufox runtime must be outside its source directory");
  }
  const original = readFileSync(join(source, "camoufox.cfg"), "utf8");
  const config = original + "\n" + controller + "\n";
  const hash = createHash("sha256");
  hash.update(executable);
  hash.update(String(statSync(executable).mtimeMs));
  hash.update(readFileSync(join(source, "version.json")));
  hash.update(config);
  const buildId = hash.digest("hex").slice(0, 16);
  const destination = join(root, buildId);
  const binary = join(destination, basename(executable));
  if (!existsSync(destination)) {
    mkdirSync(root, { recursive: true });
    const staging = mkdtempSync(join(root, "install-"));
    try {
      mirror(source, staging);
      writeFileSync(join(staging, "camoufox.cfg"), config, { flag: "wx" });
      try {
        renameSync(staging, destination);
      } catch (error) {
        if (!existsSync(destination)) throw error; // Another server may have published it.
      }
    } finally {
      rmSync(staging, { recursive: true, force: true });
    }
  }
  if (!existsSync(binary) || readFileSync(join(destination, "camoufox.cfg"), "utf8") !== config) {
    throw new Error("Incomplete Camoufox runtime");
  }
  return binary;
}

export function controllerReady(profile: string): string {
  return resolve(profile, "gai-window.ready");
}

export async function windowsLaunchOptions(profile: string) {
  const custom = process.env.CAMOUFOX_EXECUTABLE_PATH?.trim();
  const executable = custom ? resolve(custom) : launchPath(await ensureCamoufoxInstalled());
  const runtime = prepareBrowser(executable, join(cache, "camoufox"), readFileSync(script, "utf8"));
  rmSync(controllerReady(profile), { force: true });
  // Clear a recycled PID's flag once, but keep the toolbar state on browser relaunch.
  if (!initialized) {
    rmSync(flag, { force: true });
    initialized = true;
  }
  return { executable_path: runtime, env: { ...process.env, GAI_WINDOW_FLAG: flag } };
}

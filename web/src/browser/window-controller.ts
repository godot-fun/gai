import { createHash } from "node:crypto";
import {
  copyFileSync, existsSync, linkSync, mkdirSync, mkdtempSync, readFileSync,
  readdirSync, renameSync, rmSync, statSync, writeFileSync,
} from "node:fs";
import { basename, dirname, isAbsolute, join, relative, resolve, sep } from "node:path";
import { ensureCamoufoxInstalled, launchPath } from "camoufox/dist/pkgman.js";

const cache = resolve(import.meta.dirname, "../../.cache");
const flag = join(cache, `browser-${process.pid}.visible`);
const script = join(import.meta.dirname, "window-controller.cfg");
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
      continue;
    }
    if (!entry.isFile()) throw new Error(`Unsupported Camoufox distribution entry: ${from}`);
    try {
      linkSync(from, to);
    } catch {
      copyFileSync(from, to);
    }
  }
}

function installBrowser(source: string, destination: string, config: string): void {
  const root = dirname(destination);
  mkdirSync(root, { recursive: true });
  const staging = mkdtempSync(join(root, "install-"));
  try {
    mirror(source, staging);
    writeFileSync(join(staging, "camoufox.cfg"), config, { flag: "wx" });
    try {
      renameSync(staging, destination);
    } catch (error) {
      // Another server may have finished installing this build first.
      if (!existsSync(destination)) throw error;
    }
  } finally {
    rmSync(staging, { recursive: true, force: true });
  }
}

function buildId(executable: string, config: string): string {
  const hash = createHash("sha256");
  hash.update(executable);
  hash.update(String(statSync(executable).mtimeMs));
  hash.update(readFileSync(join(dirname(executable), "version.json")));
  hash.update(config);
  return hash.digest("hex").slice(0, 16);
}

/** Publish a complete private build atomically. Never patch the user's Camoufox install. */
export function prepareBrowser(executable: string, root: string, controller: string): string {
  const source = dirname(executable);
  const location = relative(source, root);
  // On a different drive, relative() returns an absolute path.
  if (!isAbsolute(location) && location.split(sep)[0] !== "..") {
    throw new Error("Camoufox runtime must be outside its source directory");
  }

  const original = readFileSync(join(source, "camoufox.cfg"), "utf8");
  const config = original + "\n" + controller + "\n";
  const destination = join(root, buildId(executable, config));
  if (!existsSync(destination)) installBrowser(source, destination, config);

  const binary = join(destination, basename(executable));
  if (!existsSync(binary) || readFileSync(join(destination, "camoufox.cfg"), "utf8") !== config) {
    throw new Error("Incomplete Camoufox runtime");
  }
  return binary;
}

export function controllerReady(profile: string): string {
  return resolve(profile, "gai-window.ready");
}

export async function windowsLaunchOptions(profile: string) {
  let executable = process.env.CAMOUFOX_EXECUTABLE_PATH?.trim();
  if (executable) executable = resolve(executable);
  else executable = launchPath(await ensureCamoufoxInstalled());

  const controller = readFileSync(script, "utf8");
  const runtime = prepareBrowser(executable, join(cache, "camoufox"), controller);
  rmSync(controllerReady(profile), { force: true });
  // Clear a recycled PID's flag once, but keep the toolbar state on browser relaunch.
  if (!initialized) {
    rmSync(flag, { force: true });
    initialized = true;
  }
  return { executable_path: runtime, env: { ...process.env, GAI_WINDOW_FLAG: flag } };
}

import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { prepareBrowser } from "../src/services/browser/window-controller";

test("Camoufox uses a private configuration and reuses only matching builds", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "gai-window-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const source = join(dir, "official");
  const cache = join(dir, "cache");
  const executable = join(source, "camoufox.exe");
  mkdirSync(join(source, "fonts"), { recursive: true });
  writeFileSync(executable, "browser");
  writeFileSync(join(source, "fonts", "test.ttf"), "font");
  writeFileSync(join(source, "camoufox.cfg"), "vendor");
  writeFileSync(join(source, "version.json"), "1");

  const runtime = prepareBrowser(executable, cache, "controller");
  const config = join(dirname(runtime), "camoufox.cfg");
  assert.equal(readFileSync(config, "utf8"), "vendor\ncontroller\n");
  assert.equal(readFileSync(join(dirname(runtime), "fonts", "test.ttf"), "utf8"), "font");
  assert.equal(prepareBrowser(executable, cache, "controller"), runtime);
  assert.notEqual(prepareBrowser(executable, cache, "changed"), runtime);
  writeFileSync(config, "damaged");
  assert.throws(() => prepareBrowser(executable, cache, "controller"), /Incomplete/);
  assert.equal(readFileSync(join(source, "camoufox.cfg"), "utf8"), "vendor");
  writeFileSync(join(source, "version.json"), "2");
  assert.notEqual(prepareBrowser(executable, cache, "controller"), runtime);
  assert.throws(() => prepareBrowser(executable, join(source, "cache"), "controller"), /outside/);
});

// Exercise the privileged controller with simulated HWNDs. Never post real keys on a test desktop.
test("only a new Open dialog of the marked hidden window receives Escape", async () => {
  const { runInNewContext } = await import("node:vm");
  const { createHash } = await import("node:crypto");
  const url = "https://example.org/upload";
  const expected = "picker-" + createHash("sha256").update(url).digest("hex");
  const source = readFileSync(new URL("../src/services/browser/window-controller.cfg", import.meta.url), "utf8");
  const handle = (id: number) => ({ isNull: () => !id, toString: () => String(id) });
  const dialog = handle(3);
  let modal = false, visible = false, marked = true, owner = 1, pid = 42, label = "打开(&O)";
  const messages: number[][] = [];
  let tick!: () => void;
  let register!: (app: object) => void;
  let paint!: (window: object) => void;
  let text = "";
  const native: Record<string, unknown> = {
    IsWindow: () => true, IsWindowVisible: (h: object) => h === dialog,
    IsWindowEnabled: (h: object) => h === dialog || !modal,
    GetLastActivePopup: () => dialog, GetWindow: () => handle(owner),
    GetWindowThreadProcessId: (_: unknown, out: {value: number}) => { out.value = pid; return 1; },
    GetClassNameW: () => (text = "#32770"), GetWindowTextW: () => (text = label),
    GetDlgItem: () => handle(4), FindWindowExW: () => handle(5),
    PostMessageW: (h: object, msg: number, key: number) => { assert.equal(h, dialog); messages.push([msg, key]); return 1; },
    CreateRectRgn: () => handle(7),
  };
  const ctypes = {
    open: () => ({ declare: (name: string) => native[name] ?? (() => 1) }),
    voidptr_t: handle, UInt64: Number,
    uint32_t: () => ({ address() { return this; } }),
    char16_t: { array: () => () => ({ readString: () => text }) },
  };
  const file = () => ({
    path: "", initWithPath(p: string) { this.path = p; },
    exists() { return this.path === "flag" ? visible : marked && this.path === expected; },
    get lastModifiedTime() { return Date.now(); }, append() {}, create() {},
  });
  runInNewContext(source, {
    getenv: (name: string) => name === "GAI_WINDOW_FLAG" ? "flag" : "picker-",
    ChromeUtils: { importESModule: () => ({ ctypes, setInterval: (fn: () => void) => { tick = fn; } }) },
    Ci: { nsIFile: {} }, Cc: {
      "@mozilla.org/file/local;1": { createInstance: file },
      "@mozilla.org/security/hash;1": { createInstance: () => {
        const hash = createHash("sha256");
        return { init() {}, update: (bytes: Uint8Array) => hash.update(bytes), finish: () => hash.digest().toString("latin1") };
      } },
    },
    Services: {
      appinfo: { processID: 42 }, dirsvc: { get: file },
      wm: { addListener: (listener: {onOpenWindow: typeof register}) => { register = listener.onOpenWindow; } },
      obs: { addObserver: (fn: typeof paint) => { paint = fn; } },
      console: { logStringMessage: (message: string) => assert.fail(message) },
    },
  });
  function addWindow(id: number) {
    const app = { QueryInterface: () => ({ nativeHandle: id }) };
    register(app);
    paint({ TextEncoder, gBrowser: { selectedBrowser: { currentURI: { spec: url } } },
      docShell: { treeOwner: { QueryInterface: () => ({ getInterface: () => app }) } } });
  }
  addWindow(1);
  modal = true; tick(); // Already open when the controller starts.
  modal = false; tick();
  modal = true; marked = false; tick();
  modal = false; marked = true; tick();
  modal = true; owner = 2; tick();
  owner = 1; pid = 99; tick();
  pid = 42; label = "Save"; tick();
  label = "Open"; visible = true; tick();
  assert.deepEqual(messages, []);
  visible = false; modal = false; tick(); tick();
  modal = true; tick(); tick();
  assert.deepEqual(messages, [[0x100, 27], [0x101, 27]]);
  modal = false; addWindow(2); tick();
  modal = true; tick();
  assert.equal(messages.length, 2);
});

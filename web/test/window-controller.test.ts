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


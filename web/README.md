# gai-web-server

Install:

```bash
.dependency/node/npm.cmd install --prefix web
```

Start:

```bash
.dependency/node/npm.cmd start --prefix web
```

Test (start the server first; integration tests call its HTTP endpoints):

```bash
.dependency/node/npm.cmd run test --prefix web
```

Typecheck:

```bash
.dependency/node/npm.cmd run typecheck --prefix web
```

Imports must mark types explicitly with `import type` or an inline `type` modifier. The runtime is
esbuild through `tsx`, and `verbatimModuleSyntax` makes TypeScript reject ambiguous imports.

## Video downloads

`POST /video/download` starts one background download. Send JSON with a required `url` and
an optional absolute local `outputDir`. Bilibili episode links
(`/bangumi/play/ep...`), BV links (`/video/BV...`, including `?p=2`) and `b23.tv` links
to those pages are supported. Each request saves one episode or part.

```json
{
  "url": "https://www.bilibili.com/bangumi/play/ep744289?spm_id_from=333.337.0.0",
  "outputDir": "D:/videos/ep744289"
}
```

HTTP 202 means the job was accepted. Poll `POST /video/download/status` with the returned
task ID, for example `{"taskId":"ad32be7a-15f8-4ae2-99eb-1633cb5d604c"}`. Polling returns
HTTP 200 for a known task, including a failed download. Stop polling at `completed` or `failed`.

| Status | Meaning |
| --- | --- |
| `pending` | Waiting for one of two active slots. Up to 32 additional jobs can wait. |
| `parsing` | Reading player data in a temporary page using the existing browser profile. |
| `downloading` | Streaming to disk. `downloadedBytes` counts both tracks. `totalBytes` and percentage `progress` appear when sizes are known. |
| `completed` | Use `videoPath` directly unless `audioPath` is also present. When both paths are present, the caller handles muxing. |
| `failed` | Read `error.code` and `error.message`. No partial output is published. |

Files are saved as `video.mp4` or `video.m4s` and optional `audio.m4s` in the requested directory.
The default directory is a folder named after the video under Downloads. Existing files get
numbered siblings. The server checks transfer sizes when known and preserves the original bytes.
It does not inspect tracks or merge files. Duration comes from the site.

The resolver listens before navigation. It gives the site three seconds to autoplay, then
hovers over the player and waits for the play button to appear. If clicking it does not
start playback, the resolver calls `video.play()`. If the browser blocks playback with
`NotAllowedError`, it retries once muted. It waits up to 15 seconds
for the main player to start, then collects responses for another 10 seconds even if autoplay
was blocked. It chooses the highest-resolution complete source for the requested episode or
part and keeps its matching audio.
The original player stays open during the transfer. The service releases the page after all
requested tracks have been saved, or when the task fails or is cancelled.

Episode selection uses the current player response and ignores the season-level `allow_download` flag.
The service rejects previews (`VIDEO_PREVIEW_ONLY`), regular uploads with downloads disabled
(`VIDEO_DOWNLOAD_DISABLED`) and DRM media
(`VIDEO_DRM_PROTECTED`). The current implementation supports single-file MP4 and MP4-based
DASH. It does not record live streams or download playlists.

Invalid requests return HTTP 400. An unknown or expired task returns HTTP 404.
Task status stays in memory for one hour after completion or failure. Stopping the
server cancels pending and active work and clears task history. Saved files remain on disk.

## Browser control

On Windows, GAI runs headed Camoufox with one window per active task. The window pool replaces
the tab when a task finishes. The toolbar shows and hides those same windows without restarting
the browser or changing sessions. Camoufox still uses GeoIP for timezone and locale, and it does
not use Windows location or open the system Location settings page.

The server prepares a versioned runtime in `.cache/camoufox`, using hard links where available.
It appends the bundled `src/services/browser/window-controller.cfg` only to the private copy of
`camoufox.cfg`. Ship both the TypeScript source and the controller file. The controller masks
new windows synchronously before their first paint and checks `.cache/browser-<node-pid>.visible`
every 80 ms for toolbar changes. Windows launches start hidden by default. Set
`BROWSER_VISIBLE = true` in `web/.env` to show the window on startup.
When `GET /healthy` reports `internalWindowControl` as false or omits it, the Windows app falls back
to its native window hook after the server becomes ready. `GET /healthy` answers `200` with
`status: "ok"` whenever the server is listening; `browser` reports `ready` or `disconnected`. Closing
the last Camoufox window ends the browser process, so the server relaunches it in the background and
the next browser request opens a fresh page instead of failing.

### Run an action batch

The GAI tool `browser` accepts a single non-empty `actions` array. Godot adds the integer
`sessionId` and a cache path for previews and sends the batch unchanged to `POST /browser/execute`.
The server validates every action before acquiring the session's page. Supply string fields as
JSON strings (for example, `"text": "42"`) and omit unused optional fields. Each session queues complete
batches, including the final observation, so two calls cannot interleave. Begin a new session with
`open` and an absolute HTTP or HTTPS URL. A missing session otherwise returns HTTP 400 with
`BROWSER_SESSION_NOT_FOUND`. The page stays open until the agent run ends.

```json
{
  "sessionId": 123,
  "actions": [
    { "action": "open", "url": "https://example.com/" },
    { "action": "elements" }
  ]
}
```

Use at most one observation, always at the end. `elements` returns interactive handles in
`snapshot`, `markdown` extracts the readable page and `screenshot` returns the visible page image to the
model. An explicit screenshot requires an absolute `screenshotPath` ending in `.png`, `.jpg`, `.jpeg`
or `.webp`. For other batches, supplying a path requests a UI preview. A single `open` skips the
preview. Each batch takes at most one screenshot. Godot keeps the path in the UI details and
omits it from the text sent to the model.

### Element references

Elements are Playwright's own aria snapshot YAML (`ariaSnapshot({ mode: "ai" })`), cut down to what a
task can act on: every interactive node and the landmarks that hold it, with prose, headings and
static text dropped (read those with `markdown`). A node Playwright marks `[cursor=pointer]`
stays even when its role is not interactive — pages wire clicks onto plain `div`/`p` elements, and a
modal `Close` is the usual one:

```yaml
- banner [ref=e2]:
  - link "Sign in" [ref=e3] [cursor=pointer]:
    - /url: /login
- main [ref=e4]:
  - textbox "Email" [ref=e6]: me@example.com
  - button "Submit" [ref=e7]
```

The snapshot walks every frame and open shadow root and keeps only rendered nodes, and prints the
value a field holds. Passwords and values whose field type can no longer be verified appear as `••••`. A link target on
the page's own origin is printed as its path (`/url: /login`) and another origin keeps its host, so
the URL never costs more than it has to. The output is cut at a line boundary once it reaches the tool
output budget. `[ref=eN]` is a main-frame handle; iframe content uses prefixes such as `[ref=f1e2]`,
and actions resolve both through Playwright's `aria-ref=` selector. Refs go stale when their document
changes, so observe elements again after navigation or a page-changing action.

Snapshot sizes, the blocked `playwright-core` upgrade and the optimizations still on the table are
tracked in [SNAPSHOT_OPTIMIZATION.md](SNAPSHOT_OPTIMIZATION.md).

### Interact with the current page

For example, use the ref returned by the previous call to click a link and read the destination.

```json
{
  "sessionId": 123,
  "actions": [{ "action": "click", "ref": "e3" }, { "action": "markdown" }],
  "screenshotPath": "C:/tmp/action.webp"
}
```

Navigate with `open`, `back`, `forward` or `reload`. For page interaction, use `click`, `type`, `press`,
`hover`, `hold`, `drag`, `select`, `upload`, `scroll` or `dialog`. `press` defaults to the focused
element. `scroll` brings an optional target into view or scrolls one screen `down` (default) or `up`.
Targeted actions take a ref from an elements observation
or a Playwright selector. Playwright waits for a selector to appear, including after a previous
action changes the page. An expired ref fails immediately even if a selector was also supplied.
`{"action":"hold","ref":"e3"}` holds the left mouse button on the element
for one second and releases it. `drag` moves from `ref` or `selector` to `toRef` or `toSelector` in one step,
e.g. `{"action":"drag","ref":"e3","toRef":"e4"}`.

`upload` targets a file input (including hidden inputs) or its chooser
button with `files`, a non-empty array of absolute local file paths. Selection can start a transfer
immediately. Observe the page separately to verify completion. `type` requires `text`, `press` requires `key`, and `select` requires
`value`. The session handles page settling. A click follows a popup opened by its own page.
When the current tab finishes parsing a new document, the next step can run immediately.
Simple controls get a 300 ms window for a popup. New-window targets, inline popup handlers
and pages with script tags retain the 1.5 s window for delayed or delegated opens.

An `alert`, `confirm` or `prompt` blocks the page. The response includes `dialog` with its `type` and
`message` and leaves the title and screenshot fields empty. Answer with
`{"action":"dialog","value":"accept"}` or `{"action":"dialog","value":"dismiss"}`.
For prompts, supply the answer in `text`. If another dialog opens immediately, answer it before continuing.

### Results and failures

`POST /browser/execute` returns the following fields.

```text
{ ok, summary, completedActions, failedAction, observation, url, title, error,
  snapshot, markdown, dialog, screenshotPath, screenshotError }
```

- Invalid parameters, an invalid preview path or a misplaced observation return HTTP 400 before any actions run.
- `summary` contains one line per requested action, such as `click(Search)\ntype(Search, Godot)\npress(Enter)`.
  Chat shows action names immediately, then replaces them with this summary.
  Steps after a failure appear as `type(skipped)`, for example. Targets use page labels when available,
  falling back to refs or just the action. Ordinary typed text appears in chat history with line breaks escaped.
  Password and one-time-code fields identified by type or autocomplete are masked. If the target cannot
  be inspected, the text is omitted. Selector strings and upload paths are omitted.
- A page failure returns HTTP 200 with `ok: false`. The server stops at the first failure.
  `completedActions` counts successful actions and `failedAction` is the one-based failure position
  (zero on success). Earlier actions remain in effect. Check the page before retrying a submission.
- `observation` is the completed observation name or `""`. Automatic previews never attach a model image.
  A failed preview sets `screenshotError` without failing the batch. An explicit screenshot failure fails its action.
- `dialog` is `null` when the page accepts input. Unused text fields are empty strings.

### Release a session

`POST /browser/close` closes and forgets one session's page:

```json
{ "sessionId": 123 }
```

## HTML animation playback

Two endpoints drive one self-contained HTML animation in the browser window, and both answer only
when their step is done, so a recorder can time its capture around them instead of guessing:

- `POST /animation/open` navigates the shared tab and answers once the page's **paused first frame**
  is on screen.
- `POST /animation/play` presses **Space** in that page and answers with the wall clock of the press.

```json
{ "htmlPath": "C:/input/product-intro.html", "duration": 15 }
```

`duration` is optional and, when present, overrides the page's own declaration.

```json
{
  "animation": "product-intro",
  "title": "Product intro",
  "durationMs": 15000,
  "requestedWallClockMs": 1795094051070,
  "openedWallClockMs": 1795094051180
}
```

`title` is the loaded page's `document.title`, and `durationMs` comes from
`<meta name="animation-duration" content="15">` read after load, so a caller never has to parse the
HTML itself. A page that declares neither and a request without `duration` answers `400` with code
`INVALID_ANIMATION_DURATION`.

The page stays paused after `open`, so browser startup, page load, font loading, window placement and
fullscreen all finish before recording begins; only the Space press has to fit inside the video. The
animation must start on `Space` and stay still until then.

`POST /animation/play` takes no body and replies with `{ animation, requestedWallClockMs,
playedWallClockMs }`, where `playedWallClockMs` is the system wall clock (epoch ms) of the key press,
for correlating recorder logs.

`POST /animation/close` takes no body, closes the playback tab and replies with
`{ "status": "closed" }`. The next `open` starts from a fresh page.

One page is reused and nothing queues: a second `open` navigates the tab away from the previous
animation, so record one animation at a time. `/animation/play` before any open answers `409` with
code `ANIMATION_NOT_OPEN`. Playback needs the browser window on screen; the agent app hides the real
window on Windows. The endpoints never screenshot the page — capture belongs to the recorder, which
uses FFmpeg's Desktop Duplication API (`ddagrab`) plus NVENC.

## MCP

Copy `web/mcp.example.json` to `web/mcp.json` and configure one or more stdio or Streamable HTTP
servers. The agent discovers them through `GET /mcp/tools` and calls them through `POST /mcp/call`.
Without `mcp.json`, MCP is disabled. Set `MCP_CONFIG_PATH` to load another configuration file.

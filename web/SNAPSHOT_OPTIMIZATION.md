# 浏览器元素快照的体积与依赖优化备忘

适用于 GAI 本地 WebServer 的 `/browser/observe`（`mode=elements`）。实现基线是提交 `cec9587f`（`shortenUrls`）与 `b4a13837`（aria YAML 化）。接口说明见 [README](README.md)，浏览器进程与窗口机制见 [CAMOUFOX_WINDOW_CONTROL.md](CAMOUFOX_WINDOW_CONTROL.md)。

**一句话现状。** 元素快照 = Playwright 的 `ariaSnapshot({ mode: "ai" })` 原始 YAML，按行裁剪掉正文与结构壳、同源 `/url` 缩短成路径、密码值脱敏，最后按 24k 字符截断。想再优化，先看第 2 节的阻塞项和第 4 节还没做的几项。

| 需要做的事 | 从这里开始 |
| --- | --- |
| 想升级 Playwright 拿上游相对 URL | [为什么没升级](#upgrade-blocked) · [解除阻塞后的清单](#upgrade-checklist) |
| 页面快照仍然太大或被截断 | [体积数据](#measurements) · [待评估的优化项](#backlog) |
| 改快照处理逻辑 | [当前流水线](#pipeline) · [已知行为](#notes) |

<a id="pipeline"></a>
## 1. 当前流水线

[aria.ts](src/services/browser/aria.ts) 和 [browser-session.ts](src/services/browser/browser-session.ts) 的分工：

1. `page.locator("body").ariaSnapshot({ mode: "ai", timeout })` —— Playwright 在页面内构建可访问性树、为节点分配 `[ref=e12]` / `[ref=f1e2]`，iframe 内容内联。空快照重试一次（文档可能还在解析）。
2. `pruneSnapshot` —— 只保留可交互角色（link / button / textbox / checkbox / combobox / option / menuitem* / tab / switch / slider / spinbutton / summary / treeitem 等）和承载它们的结构容器（navigation / main / banner / contentinfo / complementary / form / dialog / region / search / menu / menubar / tablist / toolbar / tree / grid / iframe）；带 `[cursor=pointer]` 标记的节点即使角色是 `paragraph` / `generic` 也保留（页面把点击处理绑在普通 `div`/`p` 上，例如模态框的 Close，见 [已知行为](#notes)）；其余 `heading` / `paragraph` / `text` / `generic` 丢弃并把子孙上提；没有可交互子孙的 landmark 整段丢弃。保留节点自己的 `/url`、`/placeholder` 属性和 `: value`。
3. `shortenUrls(text, page.url())` —— 同源链接打印成路径（`/url: /next?x=1`），跨域保留主机名。这是手写版 Playwright 1.66 行为（见第 2 节）。原值若是 JSON 引号仍保持引号。
4. `maskPasswords` —— 对带值的 `textbox` 用 `aria-ref=` 回查 `input[type=password]`，命中把值换成 `••••`（Playwright 会明文打印密码值）。
5. `truncateSnapshot` —— 24k 字符（`MAX_SNAPSHOT_CHARS`）按行截断并加提示后缀。

`mode=markdown`（Defuddle 抽正文）保留，正文阅读用它；`mode=elements` 只管可操作面。空结果提示：`(page has no interactive elements; use mode=markdown to read its text)`。

<a id="upgrade-blocked"></a>
## 2. 为什么没有升级 playwright-core

想升到 1.66 是为了两件事：**AI 快照把链接 `/url` 改成相对 `document.baseURI`**（Playwright 1.66 breaking changes；`iframe` 节点附带 `/baseURI`），以及 **`page.getByRef('e2')`**（1.64，比拼 `aria-ref=` 选择器干净）。现在订的版本是 `playwright-core 1.62.0`。

**阻塞点：Camoufox 不支持 `playwright-core >= 1.63`。** 各版本实测的 `peerDependencies`：

| 包版本 | 发布日期 | `playwright-core` 要求 |
| --- | --- | --- |
| `camoufox@0.5.9`（当前安装） | 2026-11-01 | `<1.63` |
| `camoufox@0.5.11`（最新，依赖 `camoucat >= 0.5.10`） | 2026-12-13 | — |
| `camoucat@0.5.12` | 2026-12-14 | `<1.63` |
| `camoucat@0.5.13-beta.2` | 2026-12-19 | `<1.63` |

`camoufox@0.5.9` 的 `package.json` 注释原文：`Range mirrors python/pyproject.toml's playwright = "<1.63": every Playwright minor is free to change Juggler, so the ceiling is bumped deliberately, with a run of make -C browser tests`。

**实测结果（2026-12-20）：** 把 `playwright-core` 装到 `1.66.1`，用 Camoufox 起浏览器打开本地页面，`page.goto` 之后会在 `page.evaluate` 抛 `Execution context was destroyed, most likely because of a navigation`（`setContent` 同样失败）。Juggler 协议对不上，直接用不了；已退回 `1.62.0` 并保持 exact 锁定，`package.json` / `package-lock.json` 无改动。

复现命令（在 `web/` 下）：

```powershell
.\.dependency\node\npm.cmd install playwright-core@1.66.1 --save-exact --prefix web
# 启动服务器后跑真实浏览器集成测试；失败即协议不兼容
.\.dependency\node\npm.cmd start --prefix web
.\.dependency\node\npx.cmd tsx --test web/test/browser.test.ts
.\.dependency\node\npm.cmd install playwright-core@1.62.0 --save-exact --prefix web
```

<a id="upgrade-checklist"></a>
### 解除阻塞后的升级清单

1. 先升 Camoufox：`npm view camoufox peerDependencies`、`npm view camoucat peerDependencies`，确认上限已经放开到 `>=1.66`（或不再声明 peer 上限）。
2. 升 `playwright-core` 到 `1.66+`（`--save-exact`），跑 `web/test/browser.test.ts` 全套真实浏览器用例 —— 它们是判断 Juggler 兼容的唯一有效手段，单测和 typecheck 看不出来。
3. 删掉 `aria.ts` 的 `shortenUrls` 及其用例，改用上游输出的相对 `/url`（断言改成 `/url: /next` 形式；注意 Playwright 1.66 起 iframe 节点会多出 `/baseURI`）。
4. `browser-session.ts` 中 `page.locator(\`aria-ref=${ref}\`)` 可以换成 `page.getByRef(ref)`（动作解析与回查密码两处都需要 ref 是否带 `f1e12` 帧前缀的差异验证）。
5. 1.66 还会给必填控件输出 `[required]`、`<option>` 名称改用 `label` 属性 —— 检查 `test/aria.test.ts`、`test/browser-session.test.ts` 里对输出逐字的断言。
6. 1.66 之前的 1.63 提供 `ariaSnapshotJSON()`（JSON 形式快照），如果用得上，`pruneSnapshot` 可以从 YAML 文本解析改成处理 JSON。

<a id="measurements"></a>
## 3. 体积数据（2026-12-20，真实抓取）

未截断的完整 `ariaSnapshot({ mode: "ai" })`、当前裁剪后（`shortenUrls` 之前测的，所以 `/url` 行还是绝对值）、以及 `mode=markdown`：

| 页面 | 完整 YAML | 裁剪后 elements | 被 24k 截断 | 链接数 | `/url` 行（字符数） | 去掉 `/url` 后 | markdown |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Wikipedia《Playwright (software)》 | 60 678 | 22 289 | 否 | 184 | 184 行 / 10 383 | 11 906 | 11 255 |
| MDN `getBoundingClientRect` | 88 926 | 23 994 | **是** | 205 | 205 行 / 12 315 | 11 679 | 3 935 |
| Hacker News 首页 | 43 999 | 17 499 | 否 | 193 | 193 行 / 6 873 | 10 626 | 5 962 |
| GitHub Docs / Actions | 13 958 | 4 946 | 否 | 31 | 31 行 / 1 611 | 3 335 | 2 061 |
| example.com | 1 200 | ~200 | 否 | 1 | 1 行 / 33 | — | — |

结论：链接多的页面里，**链接自身（行 + `/url`）占了一半以上体积**；同源 `/url` 改成路径后这部分会明显缩小，但与 `markdown` 的量级差异仍然存在（`markdown` 去掉了导航/页脚、没有缩进和 ref）。所以两个模式互补，都不能删。

量法（服务器已启动时）：

```ts
const opened = await client.post(`${base}/browser/open`, { sessionId, url });
const el = await client.post(`${base}/browser/observe`, { sessionId, mode: "elements" });
const md = await client.post(`${base}/browser/observe`, { sessionId, mode: "markdown" });
console.log(el.data.snapshot.length, el.data.snapshot.includes("snapshot truncated"), md.data.markdown.length);
```

完整未截断长度要绕过 24k 截断：直接用 `playwright-core` + Camoufox 调 `page.locator("body").ariaSnapshot({ mode: "ai" })` 并打印 `length`。

<a id="backlog"></a>
## 4. 待评估的优化项（参考同类项目的做法）

调研过 microsoft/playwright-mcp、ChromeDevTools/chrome-devtools-mcp、browser-use、Browserbase Stagehand；下列都**没做**，按性价比排序：

| 项 | 怎么做 | 收益 | 代价 / 备注 |
| --- | --- | --- | --- |
| `observe` 增加 `target`（ref 或选择器）和 `depth` | 把 `page.locator("body").ariaSnapshot(...)` 换成目标 locator，并传 `depth` | 大页面只读子树，不受 24k 截断影响；playwright-mcp 的 `browser_snapshot { target, depth }` 就是这个 | 本轮实现过又按需求撤掉：多两个工具参数和一套错误路径，暂时认为复杂度不值。注意读子树会替换最新快照的 ref 表，旧 ref 立即失效 |
| `browser_find` 式搜索 | 在快照文本里按 `text`/`regex` 找，只回匹配行 + 几句上下文 + 从根路径，用 `...` 省中间层 | 大页面里定位单个元素时比整份快照便宜得多（playwright-mcp 的卖点） | 要处理“从根路径”就得回到树结构 |
| 大快照落盘 | 像 `screenshotPath` 一样给 `observe` 一个 `path`，写文件后在响应里只回路径，模型用 `read` 读 | 避免一次 observe 吃掉整个上下文 | 需要新的 tool 参数与文件命名规则 |
| 动作后附带快照 | `act` 的响应里带一份新 `elements` 快照 | 省一轮 `observe` 往返；playwright-mcp 默认这样 | 快照要花时间；我们目前只回截图，模型需再调 `observe` |
| 排除噪声区域 | Stagehand `ignoreLocators` 式：按选择器把导航/页脚/浮窗连同子孙从快照里删 | 链接爆炸页（如 MDN 205 个侧栏链接）可缩 3–5 倍 | 与 `target` 同属一个参数面，需先定要不要加参数 |
| 重复链接折叠 | 同名同角色的 `link` 只留前 N 个（旧实现里有 `maxPerName: 2`、`maxLinks: 180`） | 页脚/导航重复链接巨大的页面收益明显 | 上一轮为了“完全拥抱 Playwright YAML”删掉了；要么回到选优，要么只做简单去重 |
| 稳定 ref | Chrome DevTools MCP 用 `loaderId + backendNodeId` 缓存 uid，跨快照同元素同 id；browser-use 还标出“上一步之后新增的元素” | 模型可跨步引用同一元素 | Playwright 的 `[ref=eN]` 只对最新一次 `ariaSnapshot` 有效（`_lastAriaSnapshotForQuery`），自建映射等于放弃 `aria-ref=` 选择器，工作量大 |

参考：

- Playwright MCP 快照文档 <https://playwright.dev/mcp/snapshots>、仓库 <https://github.com/microsoft/playwright-mcp>
- Chrome DevTools MCP 文本快照实现 <https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/main/src/TextSnapshot.ts>（其 issue #716 记录维基百科条目单次快照 427,400 字符）
- browser-use 页面感知管线 <https://github.com/sandgardenhq/dh-library/blob/main/content/en/browser-use/03-how-the-agent-sees-the-page.md>
- Stagehand `observe` <https://docs.stagehand.dev/v4/basics/observe>

<a id="notes"></a>
## 5. 已知行为与坑

- **ref 生命周期**：Playwright 的 `aria-ref=` 只认该帧最近一次 `ariaSnapshot`（内部 `_lastAriaSnapshotForQuery`）。同一文档重复快照编号稳定、普通点击/输入不掉 ref，但导航、或同一帧被重新快照后，旧 ref 全部失效；我们的工具描述也写着“observe again before the next targeted action”。
- **非语义化点击目标**：只按 ARIA 角色筛会漏掉页面把 click 绑在 `div`/`p` 上的控件（典型是 the-internet `entry_ad` 的 `<div class="modal-footer"><p>Close</p></div>`，ARIA 里只是一个 paragraph，ref 有但行被剪掉，模型看得到 ref 号空档却看不到元素）。`pruneSnapshot` 因此额外保留 Playwright 标了 `[cursor=pointer]` 的节点：它只标在计算样式 `cursor: pointer` 的最外层节点上（子节点不会重复标），所以命中率等于页面自己给的可点提示。误报仅在页面给纯装饰元素设了 pointer 光标时，代价是多一行（例如 `<label>` 会显示成可点的 `generic: Username`），且保留下来的可点节点会额外保留其直接 `- text:` 子行，这样 `<div onclick>Card with <a>…</a></div>` 这类无名可点容器仍带着自己的文字标签；注意别把引号名字里出现的 `[cursor=pointer]` 当成标记（`readKey` 会跳过 JSON 引号字符串，有用例覆盖）。
- **帧前缀**：同一个页面被窗口池复用后，主帧的 ref 会带帧序号前缀（见过 `f1e13`、`f3e13`），`aria-ref=f3e13` 照样解析。测试里写正则要允许 `(?:f\d+)?e\d+`，不能假设主帧没有前缀。
- **密码**：Playwright 的 AI 快照会打印 `input[type=password]` 的明文值（`- textbox [ref=e7]: secret`），脱敏只能我们自己做；同时确保 `secretValueRefs` 只看 `textbox` 且带值的行。
- **`mode=markdown` 不能删**：见第 3 节数据，链接多的内容页 elements 会撞 24k 截断，markdown 只有它的 1/10–1/6。
- **`page.locator("body")` 在无 `body` 的文档（XML/SVG 响应）返回空串**，不是抛错；`readAriaSnapshot` 里 catch 只为兜底。

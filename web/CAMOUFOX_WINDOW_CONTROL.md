# Windows 下 Camoufox 窗口闪现问题与显隐机制维护指南

适用于 GAI 的 Windows 桌面端和本地 WebServer。本文以提交 `da57bee4` 为实现基线。常规安装和接口说明见 [README](README.md)。

**启动时显示浏览器**。在 `web/.env` 中单独写一行 `BROWSER_VISIBLE = true`，重启 GAI 或单独运行的 WebServer 即可。设为 `false` 或省略时默认隐藏。运行中点 GAI 工具栏的地球按钮即可切换，不会改写启动设置。

**升级后先看这三件事。** 确认实际启动的是带控制脚本的运行目录，确认 `GET /healthy` 返回 `internalWindowControl: true`，再观察隐藏状态下新窗口第一次进入可见状态时是否已经有空区域。前两项都正常，仍然需要验证第三项。它们分别回答了“启动了哪个程序”“内部脚本有没有运行”和“它执行得够不够早”。

| 需要做的事 | 从这里开始 |
| --- | --- |
| 全新克隆或换机器 | [首次运行](#setup) |
| 了解为什么会闪、为什么保留窗口池 | [问题和方案演进](#history) |
| 修改启动、窗口或会话逻辑 | [启动链路](#launch) · [窗口时序](#timing) · [窗口池](#pool) |
| 工具栏失效或只在启动时闪 | [状态同步](#state) · [故障定位](#diagnosis) |
| 升级 Camoufox、Playwright 或打包方式 | [升级清单](#upgrade) · [验证与回滚](#verify) |

<a id="setup"></a>
## 1. 全新克隆和首次运行

**无需手改官方 `camoufox.cfg`，无需编译 Camoufox。** [window-controller.cfg](src/services/browser/window-controller.cfg) 和 [window-controller.ts](src/services/browser/window-controller.ts) 随 Git 分发。前者是浏览器内部执行的 JavaScript，后者在启动前生成私有运行目录。用户机器上的缓存、配置目录和状态文件不需要从旧机器复制。

另有一项独立的首次运行要求。当前仓库跟踪 [`.env.example`](.env.example)，忽略 `web/.env`。缺少它时，[WebServer.gd](../agent/server/WebServer.gd) 的 `load_server_config()` 会记错误并保留端口 33713，[config.ts](src/config.ts) 在环境未指定端口时使用 3000。两端可能各自启动成功却无法通信。模板里的端口为 33713。

以下 PowerShell 示例都从仓库根目录开始，假设已准备好项目自带的 Node.js。已有配置时不要覆盖。

```powershell
if (-not (Test-Path -LiteralPath web/.env)) {
    Copy-Item -LiteralPath web/.env.example -Destination web/.env
}
Select-String -Path web/.env -Pattern '^\s*(HOST|PORT|LOCALAPPDATA|CAMOUFOX_USER_DATA_DIR)\s*='
```

检查 `web/.env` 后再启动。没有本地代理时清空模板中的 `BROWSER_PROXY = http://127.0.0.1:10809`，写作 `BROWSER_PROXY =`。Godot 启动时传入的非空 `--proxy-address` 优先。代理还会改变默认搜索引擎，排查搜索超时时请一并记录。保持 `HOST = 127.0.0.1`，本地接口没有鉴权。让 `HOST`、`PORT` 各占一行，不要在值后附行内注释。

```powershell
.\.dependency\node\npm.cmd ci --prefix web
```

平时由 GAI 启动服务。单独调试时，可在一个终端执行下面命令，在另一个终端做健康检查。不要让两个服务同时使用同一个端口或 Firefox 用户目录。独立运行的 Windows 浏览器也默认隐藏，单测工具栏时应让 GAI 连接到同一个服务。

```powershell
.\.dependency\node\npm.cmd start --prefix web
```

```powershell
# 使用模板端口。若修改了 web/.env，请同步改这里。
$baseUrl = 'http://127.0.0.1:33713'
$health = Invoke-RestMethod "$baseUrl/healthy"
$health | Format-List status,browser,pid,internalWindowControl,uptimeSeconds
$flag = Join-Path 'web/.cache' "browser-$($health.pid).visible"
Test-Path -LiteralPath $flag
```

正常的 Windows 内部控制模式应看到 `status = ok`、`browser = ready`、正整数 `pid` 和 `internalWindowControl = True`。默认隐藏时最后一行应为 `False`。首次安装可能需要下载浏览器和相关资源。Godot 的 `async_wait_for_startup()` 等待 30 秒，超时时先看下载、代理和启动日志。

<a id="history"></a>
## 2. 问题、约束和方案演进

### 2.1 用户看到的现象

工具栏处于隐藏状态，调用浏览器工具时，桌面偶尔出现一帧浏览器或短暂出现任务栏图标，随后消失。任务结束时再枚举窗口通常只看得到已经隐藏的结果。冷启动、并发需要扩容、网页打开弹窗、自动化点击让已有窗口再次显示，都要分别复现。

设计时需要同时满足以下条件。

- 用户可以随时打开真实窗口，接管当前页面，再隐藏并继续自动化。切换显隐不能重建浏览器、重载页面或清空登录状态。
- 两个活跃任务各自使用一个窗口、一个工作 Tab。多个会话共用同一窗口下的不同 Tab 曾出现活动标签、焦点和输入竞争。
- 后台仍能导航、点击、等待页面、提取正文和截图。用无头浏览器替换 Windows 的有界面实例无法直接显示原来的桌面窗口。其他平台当前仍走无头路径。
- 尽量沿用官方预编译发行包，避免每次升级都要维护 Firefox 原生补丁。

### 2.2 如何沿 Git 历史复查

| 提交 | 当时解决了什么 | 仍需关注什么 |
| --- | --- | --- |
| `b5a8b5e7` | 按 Agent 会话隔离 Page | 页面独立不等于原生窗口独立 |
| `05ab2168` | 工具栏通过进程树、窗口枚举和 `ShowWindowAsync` 显隐 | 本次扫描之后新建的窗口不在列表里 |
| `4db878c0` | 监听窗口显示事件，按来源 Page 识别弹窗 | 收到显示通知时桌面可能已出现内容 |
| `5b057486` | 复用 Firefox 窗口，在主线程处理 Hook | 减少了新建次数，冷启动、扩容、弹窗仍会创建 HWND |
| `539dee73` | C++ 模块改名为 `native_os_browser.cpp` | 追溯旧代码时也要查 `browser_window.cpp` 和 `native_os.cpp` |
| `5fa4c445` | 简化 Hook，给隐藏窗口设置空区域 | 可保护已处理过的窗口，首次设置仍依赖外部事件到达 |
| `da57bee4` | 在 Camoufox 内部注册窗口时同步设置区域，增加能力回报 | 后续升级必须重新验证 Firefox 回调顺序、特权接口和启动器 |

```powershell
git show --stat da57bee4
git diff 5fa4c445 da57bee4 -- web/src agent/server/WebServer.gd agent/views/toolbar/BrowserButton.gd
git log --follow --oneline -- cpp/src/native_os_browser.cpp
```

### 2.3 决定性差异在执行顺序

```text
外部 Hook    创建 HWND → Windows 投递事件 → Godot 收到回调 → 设置空区域 / 异步隐藏
                         ↳ Firefox 可能已在此期间显示窗口

内部控制     创建 HWND → onOpenWindow 同步设置空区域 → Firefox 首次显示和初始化
                                                     → delayed startup 后 SW_HIDE
```

外部 `WINEVENT_OUTOFCONTEXT` 回调依赖消息分发。即使监听 `EVENT_OBJECT_CREATE`，也无法保证另一个进程完成处理后 Firefox 才继续。增加线程、加快枚举或缩短定时器只能改变概率。窗口池降低创建频率，但无法覆盖第一次创建。

调研时还尝试过在注册阶段直接设置 `nsIBaseWindow.visibility = false`。在当时的版本中会阻碍首次绘制和延迟启动。最终保留 Firefox 的启动路径，先使原生窗口没有可绘制区域，再在初始化完成后隐藏。这样 Playwright 仍能拿到可工作的页面。

<a id="launch"></a>
## 3. 启动链路与生成文件

| 入口 | 维护职责 |
| --- | --- |
| [server.ts](src/server.ts) | 先等待 BrowserService 启动，再监听 HTTP |
| [browser-service.ts](src/services/browser/browser-service.ts) | 合并并发启动、传递启动参数、创建持久上下文、判断内部能力、管理窗口池 |
| [window-controller.ts](src/services/browser/window-controller.ts) | 定位发行包、构建和复用私有目录、清理旧标记、传递环境变量 |
| [window-controller.cfg](src/services/browser/window-controller.cfg) | 在 Firefox 特权环境中注册监听器、调用 Win32、处理显隐 |
| [healthy.ts](src/api/healthy.ts) | 报告实际 Node PID 和控制能力 |
| [BrowserButton.gd](../agent/views/toolbar/BrowserButton.gd) 与 [WebServer.gd](../agent/server/WebServer.gd) | 接收用户意图、同步服务状态、选用适用的控制路径 |
| [native_os_browser.cpp](../cpp/src/native_os_browser.cpp) | 兼容旧服务或内部控制不可用时的原生回退 |

### 3.1 四类位置不要混淆

以下是使用模板配置时的布局。相对路径以 WebServer 工作目录 `web/` 为基准。私有缓存路径由模块的 `import.meta.url` 推导。

```text
web/
├── src/services/browser/window-controller.cfg  Git 管理的控制脚本
├── .app_data/                                 官方下载缓存，取决于 LOCALAPPDATA
├── .cache/
│   ├── camoufox/<16 位十六进制摘要>/
│   │   ├── camoufox.exe                       实际启动的浏览器
│   │   ├── camoufox.cfg                       原始配置 + 换行 + 控制脚本 + 换行
│   │   └── version.json                       对应发行包的版本信息
│   └── browser-<Node PID>.visible             存在表示希望显示
└── .user_data/                                持久配置目录，取决于 CAMOUFOX_USER_DATA_DIR
    └── gai-window.ready                       浏览器端注册窗口后创建
```

**不要用删除 `.user_data` 的方式修复运行缓存。** 该目录还包含用户的登录和站点数据。也不要手改缓存中的二进制、字体或资源文件，它们可能和官方发行包指向同一份文件。

### 3.2 私有运行目录如何生成

1. Windows 下 `BrowserService.launch()` 调用 `windowsLaunchOptions(profile)`。指定了 `CAMOUFOX_EXECUTABLE_PATH` 时用该路径，否则通过 `ensureCamoufoxInstalled()` 和 `launchPath()` 定位官方程序。自定义路径旁也必须有可用的发行包资源、`camoufox.cfg` 和 `version.json`。
2. `prepareBrowser()` 拒绝把目标根目录放进源目录，防止镜像时递归复制。读取官方配置，在末尾追加仓库里的固定脚本。保留官方初始化代码和脚本开头的语句分隔符。
3. 对可执行文件路径、修改时间、`version.json` 原始内容和合并后的配置计算 SHA-256，取前 16 个十六进制字符。仅改脚本也会生成新目录。此摘要没有覆盖全部资源，也不代表发行包的完整性校验。
4. 首次构建在 `install-*` 暂存目录中进行。跳过根目录的官方 `camoufox.cfg`，其他普通文件优先硬链接，失败时复制。跨卷时可能需要复制数 GB 资源。独立写入配置文件可避免通过硬链接改坏原件。
5. 完成后重命名为目标目录。若其他进程已先发布，则复用目标并清理暂存目录。复用前检查程序是否存在、配置文本是否完全匹配。已有同名目录损坏会报 `Incomplete Camoufox runtime`，当前实现不会自动覆盖修复。
6. 启动前清除目标用户目录中的旧 `gai-window.ready`。同一 Node 进程首次准备成功时还会清除旧 PID 遗留的显示标记。之后同进程重启浏览器会保留显隐意图。

### 3.3 容易漏掉的第二次启动

Camoufox 的 Node 包可能在持久上下文之前启动临时 Firefox 探测 GPU。只在拿到主上下文后操作窗口会漏掉它。检查已安装包的 `web/node_modules/camoufox/dist/host_rendering.js` 中的 `hostGpu()` 和 `readGpu()`。

基线版本通过 `executable_path` 指向私有程序，通过 `env` 传递绝对路径 `GAI_WINDOW_FLAG`。探测代码过滤部分启动环境变量，包括 `CAMOU_` 前缀。改名或升级时要核对探测进程和主进程是否都收到该变量，且使用同一份私有程序。探测进程可以有自己的临时用户目录，主服务只检查指定持久用户目录里的就绪文件。只重启页面可能命中探测缓存，复现冷启动时应重启 Node。

<a id="timing"></a>
## 4. 浏览器内部如何控制窗口

### 4.1 新窗口的同步路径

`window-controller.cfg` 在 Camoufox 的 AutoConfig 环境里执行。脚本读取 `getenv("GAI_WINDOW_FLAG")`，没有路径就退出。它使用 `Services`、`Cc`、`Ci`、`ChromeUtils`、`ctypes.sys.mjs` 和 `Timer.sys.mjs`。这些属于浏览器内部能力，网页脚本和 Playwright 的页面初始化脚本没有同样的执行时机和权限。不要将网页内容、HTTP 请求或状态文件中的文本拼接到这段特权脚本。

1. `Services.wm.addListener` 收到 `onOpenWindow(app)`。通过 `app.QueryInterface(Ci.nsIBaseWindow).nativeHandle` 获取原生句柄，以 `UInt64` 转成指针并调用 `IsWindow` 校验。不要将 64 位句柄截成 32 位整数。
2. **此刻同步检查** `flag.exists()`。即使工具栏刚刚切换、定时器尚未运行，新窗口也直接采用文件反映的状态。如果要隐藏，立即执行 `hide(entry, true)`。不要在前面加入 `await`、网络请求、等待窗口标题、等待 DOM 加载或定时器。
3. 保存当前扩展样式中受管理的三个位，设置 `WS_EX_NOACTIVATE` 和 `WS_EX_TOOLWINDOW`，清除 `WS_EX_APPWINDOW`。它们分别用于避免激活、减少任务栏及窗口切换器干扰。样式本身不能阻止绘制。
4. 用 `CreateRectRgn(0, 0, 0, 0)` 创建空区域，`SetWindowRgn(hwnd, region, 0)` 立即应用。成功后系统持有区域，失败时脚本释放仍由自己持有的对象并恢复样式。空区域和传入空指针含义相反，后者会移除裁剪。
5. 将 `app → { hwnd, saved, hidden }` 放入 Map，按需在当前 `ProfD` 创建 `gai-window.ready`。关闭时 `onCloseWindow` 移除记录。每次新建窗口都要独立处理，不依赖服务是否已经就绪。
6. `browser-delayed-startup-finished` 到达时，通过 `win.docShell.treeOwner` 找回 `nsIAppWindow`。仅在该条目仍隐藏且 HWND 有效时调用 `ShowWindow(hwnd, SW_HIDE)`。如果用户已经点了显示，延迟到达的通知不能再次把窗口隐藏。

### 4.2 已有窗口的切换路径

| 动作 | 当前执行顺序 | 需要保护的行为 |
| --- | --- | --- |
| 工具栏隐藏 | 先 `SW_HIDE`，保存受管样式位，调整样式，设置空区域 | 点击或聚焦让 Firefox 再次显示已有 HWND 时仍然没有可绘制区域 |
| 工具栏显示 | Camoufox 先 `SW_HIDE`，恢复保存的三个位，用 `SetWindowRgn(hwnd, NULL, TRUE)` 移除裁剪，再用 `SW_SHOWNOACTIVATE` 显示。Godot 随后调用 `NativeOS.focus_browser_window()` 请求前台 | 复用原窗口和页面，保留 Firefox 后来修改的其他样式位。一次点击只激活一个窗口 |
| 关闭窗口 | 移除 Map 条目，后续处理前检查 `IsWindow` | 不继续操作已经销毁的句柄 |

当前逻辑假定正常浏览器窗口恢复时不需要自定义区域，保存的是三个样式位，未保存原来的区域形状。以后 Firefox 若开始依赖自定义窗口区域，应检查圆角、边框、最大化和多屏缩放下的恢复效果。

**判断闪现时要区分三种信号。** `IsWindowVisible` 反映可见样式，`GetWindowRgn` 反映裁剪区域，桌面录屏反映用户实际看到的结果。启动时可能短暂得到 `IsWindowVisible = 1` 且 `GetWindowRgn = NULLREGION (1)`，随后变为隐藏。这符合当前设计。`GetWindowRgn = 0` 可能表示未设置区域或读取失败，不能将它当作空区域。只有 Playwright 截图正常也不能证明桌面没闪。

<a id="state"></a>
## 5. 工具栏、服务状态和回退

| 状态 | 写入者 | 读取者与含义 |
| --- | --- | --- |
| `WebServer.browser_window_visible` | Godot 工具栏和同步逻辑 | 初始值取自 `BROWSER_VISIBLE`，默认隐藏 |
| `web/.cache/browser-<pid>.visible` | Node 首次准备时清理旧值，主浏览器就绪后按配置创建，后续由 Godot 切换 | 浏览器只检查存在性。存在为显示，缺失为隐藏，文件内容无意义 |
| `<profile>/gai-window.ready` | Node 启动前删除，浏览器注册窗口后创建 | Node 在上下文启动后检查，不能用上次退出留下的文件判断当前状态 |
| `/healthy.internalWindowControl` | BrowserService 启动后设置，由健康接口返回 | Godot 判断是否采用文件控制。该字段没有逐窗口回执，也不会持续检测定时器是否存活 |

`BrowserButton.on_toggled()` 调用 `WebServer.set_browser_window_visible()`。使用 `/healthy.pid` 的 **Node 服务 PID**，不要使用 Godot PID、npm 启动器的 `process_id` 或 Camoufox PID。多个克隆目录还必须核对实际服务所在目录。即使 PID 正确，向另一个克隆的 `.cache` 写文件也不会生效。

浏览器每 80 ms 检查一次期望状态，只处理状态不同的有效窗口。该间隔只影响已有窗口的手动切换，繁忙时响应可能更慢。快速连点时可能只观察到最后一次意图。切换覆盖该实例管理的所有窗口，包括空闲窗口。切换不会调用 `page.close()` 或重建上下文。

用户点击显示时，Godot 最多用一秒等待有标题的窗口可见且已解除 `WS_EX_NOACTIVATE`，再请求前台。期间如果用户隐藏窗口、切换应用或服务发生变化，就停止等待。工具栏按钮按开关切换显示和隐藏；窗口已最小化时，再次点击会隐藏它。

`async_health()` 发现服务 PID 或控制能力变化时会重新应用当前意图。常规同步和解除旧 Hook 都不请求前台。若用户在服务就绪前点过显示，且 GAI 仍有焦点，首次收到 PID 时会处理这次请求。隐藏或停止服务会取消待处理的请求。

### 哪些情况会回退

- 准备私有目录或读取脚本失败，Node 记录 `Camoufox internal window control unavailable, using NativeOS`，仍尝试默认启动。
- 上下文已启动但缺少就绪文件，能力为 `false`。旧服务缺少该字段时 Godot 也按 `false` 处理。此时由 **Godot** 调用 `NativeOS.set_browser_window_visible()`。独立运行 Node 没有 Godot 提供的回退。
- C++ 在主线程枚举 `MozillaWindowClass` 并检查进程祖先，隐藏时监听创建和显示事件，设置空区域并按需异步隐藏。当前没有专用浏览器 Hook 线程。无界面 Godot 测试通过主线程消息泵处理事件。
- 回退要等健康检查成功，因此冷启动和新窗口仍可能闪现。若 Camoufox 自身启动失败、脚本语法导致启动卡住或 HTTP 尚未监听，健康检查无法完成。此时不能指望回退自动修复。若就绪后某个新窗口处理失败，能力也未必会变成 `false`。

<a id="pool"></a>
## 6. 窗口池与会话隔离

[BrowserSessionManager](src/services/browser/browser-session-manager.ts) 以整数 `sessionId` 管理会话。[BrowserSession](src/services/browser/browser-session.ts) 串行执行同一会话的操作，首次需要页面时才取用。不同任务可以并发，窗口池不能把同一个 Page 同时交给两个任务。

1. `BrowserWindowPool` 先接收启动页。没有空闲页时先等待正在归还的窗口，仍没有才调用 `context.newPage()`。已关闭或被用户手动导航到其他地址的空闲页会跳过。
2. `browser.link.open_newwindow = 2` 让网页新开链接倾向独立窗口。自动化点击在来源 Page 上监听 `popup`，跟随弹窗后归还原页面，避免把其他会话刚打开的页面当成本次弹窗。
3. 结束任务时，`browser.tabs.closeWindowWithLastTab = false` 让关闭最后一个 Tab 后窗口保留。池先监听上下文的 `page` 事件，再关闭旧页，等待新的 `about:newtab`。关闭和领取替代页按顺序执行，避免并发归还时争用同一事件。`browser.newtabpage.enabled = false` 用于简化新标签页。
4. 新任务复用 HWND，获得新的 Page。旧页面脚本、历史和页面级状态不应交给下个任务。持久 BrowserContext 和用户目录仍然共享，Cookie、登录身份等不能视为按任务隔离。用户手动添加多个 Tab 也会改变“关闭最后一页”的前提。

升级后如果只检查 `context.pages().length`，无法区分两个窗口各一页与同一窗口两页。请同时检查 HWND 数量、任务操作结果和归还后的新页面。正常池化会保留空闲窗口，窗口数量不一定等于当前活跃任务数。

<a id="diagnosis"></a>
## 7. 按症状定位

| 症状 | 优先检查 | 下一步 |
| --- | --- | --- |
| 全新克隆后连接失败 | `.env` 是否存在，实际端口，Node 是否仍在下载 | 先单独启动服务看日志，确认双方端口相同 |
| 只有冷启动闪一次 | 是否先出现短命的 GPU 探测进程 | 把探测和主进程的路径、环境及创建时间分开记录 |
| `ready` 但内部能力为假或缺失 | 旧服务、脚本漏打包、私有目录创建失败、用户目录不同 | 确认 PID 和可执行文件路径，查服务器日志及浏览器控制台 |
| 内部能力为真但新窗口仍闪 | 首次显示是否早于 `onOpenWindow`，新窗口是否能取得有效 HWND | 对每个 HWND 独立记录注册、区域设置、首次显示和延迟启动的顺序 |
| 只在工具点击后闪 | 已复用的 HWND 是否丢失空区域 | 比较点击前后区域，检查 Firefox 是否重建 HWND 或重设区域 |
| 点击工具栏后文件没变化 | PID、能力字段、GAI 应用目录和写入权限 | 检查 `browser visibility update failed`，确认没有连到另一份克隆 |
| 文件变化但窗口不响应 | 环境变量绝对路径、定时器、窗口 Map、句柄和样式 | 查 `GAI window controller:`、`GAI window toggle:`、`Cannot mask Camoufox window` |
| 窗口不闪但启动卡住或截图超时 | 是否提前隐藏导致 Firefox 初始化受阻 | 检查延迟启动事件、空区域和实际隐藏的先后，再用本地页面排除外网问题 |
| 多会话串页或归还越来越慢 | 工作 Tab 是否在不同窗口，替代页 URL 是否改变 | 查 `Browser window reset failed`，复查弹窗来源和串行归还逻辑 |
| 只在导出包失败 | 是否漏了 `.cfg`，模块目录层级和可写路径是否仍相符 | 在最终安装目录验证文件布局、私有运行目录和健康接口 |

下面的命令只读。多个缓存目录可能都是正常历史版本，通过进程的实际路径确认正在用哪一个。若机器上另有 Camoufox，结合进程父子关系区分实例。不要只按名称判断，也不要批量结束进程。

```powershell
Get-CimInstance Win32_Process -Filter "Name = 'camoufox.exe'" |
    Select-Object ProcessId,ParentProcessId,ExecutablePath
Get-ChildItem -LiteralPath web/.cache/camoufox -Directory |
    Select-Object Name,LastWriteTime
# 以下使用模板用户目录，自定义路径时要相应替换
Test-Path -LiteralPath web/.user_data/gai-window.ready
Get-ChildItem -LiteralPath web/.cache -Filter 'browser-*.visible'
```

若需比对生成配置，使用实际进程所在目录的 `version.json` 和 `camoufox.cfg`。确认官方部分仍在、GAI 脚本只追加一次。不要根据最新修改时间猜测当前目录。旧 PID 的文件和已退出实例的就绪文件都可能仍在磁盘上。

<a id="upgrade"></a>
## 8. 升级检查清单

基线验证环境为 Windows、Node.js 24.22.0、npm 包 `camoufox` 0.5.9、`playwright-core` 1.62.0、浏览器发行包 `158.0.1` / `beta.41`、Godot 4.8。npm 包版本和浏览器版本要分别记录。锁定 [package-lock.json](package-lock.json) 不能代替检查实际运行的 `version.json`。

```powershell
.\.dependency\node\node.exe --version
.\.dependency\node\npm.cmd ls --prefix web camoufox playwright-core --depth=0
Select-String -Path web/node_modules/camoufox/dist/host_rendering.js -Pattern 'LAUNCHER_ENV|hostGpu|readGpu|firefox.launch'
```

建议先保存旧版的通过记录，再一次只升级一个层次。每次升级依次核对以下项目。

- [ ] **Node 包**。核对 `dist/pkgman.js` 的导出、安装路径、`executable_path`、`env`、`persistent_context` 和 `user_data_dir`。如果模块路径不再导出，静态导入可能在进入启动回退逻辑之前就失败。
- [ ] **发行包**。确认根目录仍有 `camoufox.cfg`、`version.json`，原始配置仍执行附加脚本。检查是否出现不支持的链接或特殊目录项。保持官方配置和浏览器安全设置不变。
- [ ] **GPU 探测**。检查临时浏览器使用的程序、环境过滤和用户目录。重启整个服务观察一次冷启动。
- [ ] **Firefox 内部接口**。核对 `Services.wm.addListener`、`nsIBaseWindow.nativeHandle`、`nsIAppWindow`、`ProfD`、`ctypes.sys.mjs`、`Timer.sys.mjs` 和 `browser-delayed-startup-finished`。接口存在还需核对事件顺序。
- [ ] **Win32**。确认句柄转换、空区域生效、窗口恢复、焦点和任务栏行为。分别测试普通、最大化、多屏及不同缩放比例。不要仅凭 `internalWindowControl` 为真宣布通过。
- [ ] **Playwright 与窗口池**。确认 `context.newPage()` 对应独立 HWND、关闭最后一个 Tab 后保留窗口、新页仍为 `about:newtab`，并确认两个会话不会争抢弹窗。
- [ ] **发布包**。确保 `window-controller.cfg` 与加载它的模块同目录。若将 TypeScript 打包到其他路径，重算 `new URL("../../../", import.meta.url)`，核对实际缓存根和 Godot 的 `Workspace.get_app_dir()/web/.cache` 一致。分别验证无缓存安装和原地升级。
- [ ] **兼容性**。用旧服务或模拟缺少能力字段的响应验证原生回退。回到新服务后确认内部模式生效。不要在一次回归里同时删掉回退路径和升级浏览器。

<a id="verify"></a>
## 9. 验证与回滚

### 9.1 可重复执行的自动化检查

类型检查和下面两组窗口相关单元测试无需启动 HTTP 服务。执行命令后检查退出码，失败时保留首个错误。

```powershell
.\.dependency\node\npm.cmd run typecheck --prefix web
Push-Location web
try {
    ..\.dependency\node\node.exe --import tsx --test test/window-controller.test.ts test/browser-window-pool.test.ts
} finally {
    Pop-Location
}
```

[控制器测试](test/window-controller.test.ts) 用模拟发行目录验证官方配置保持原样、缓存复用、版本或脚本改变后重新生成、损坏缓存和路径保护。[窗口池测试](test/browser-window-pool.test.ts) 检查并发独占、归还复用和跳过无效页面。两者都没有观察真实 Windows 桌面。

先启动单独的测试服务，再运行 Web 全量测试。测试会实际打开网页并使用固定会话 ID，避免连到正在工作的个人实例。Godot 场景从仓库根目录执行，C++ 场景要求已经有可用的 GDExtension 和扩展列表。

```powershell
.\.dependency\node\npm.cmd run test --prefix web
.\.dependency\godot\Godot_v4.8-stable_win64_console.exe --headless --path . res://agent/test/web/WebTest.tscn
.\.dependency\godot\Godot_v4.8-stable_win64_console.exe --headless --path . res://test/cpp/CppTest.tscn
```

Godot 场景应退出 0 且没有解析错误或失败日志。联网搜索失败时保存上游状态码和本地响应。基线联调时曾观察到 Google 返回 429，随后本地搜索接口返回 504。此时应保留失败记录，另用本地页面验证窗口行为。

### 9.2 不依赖外部网站的双会话复现

用单独测试实例。准备两个本地 HTML 页面，各显示不同标题和一个点击后改变文本的按钮，其中一个再放一个 `target="_blank"` 链接。可以在仓库根目录另开 PowerShell，使用项目 Python 临时提供页面。只对本机开放新建的临时目录。

```powershell
$site = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("gai-window-" + [guid]::NewGuid()))
@'
<title>A</title><button id="go" onclick="this.textContent='A done'">A</button>
<a id="popup" href="popup.html" target="_blank">open popup</a>
'@ | Set-Content -LiteralPath (Join-Path $site.FullName 'a.html') -Encoding utf8
@'
<title>B</title><button id="go" onclick="this.textContent='B done'">B</button>
'@ | Set-Content -LiteralPath (Join-Path $site.FullName 'b.html') -Encoding utf8
'<title>Popup</title><p>Popup page</p>' | Set-Content -LiteralPath (Join-Path $site.FullName 'popup.html') -Encoding utf8
.\.dependency\python\python.exe -m http.server 38127 --bind 127.0.0.1 --directory $site.FullName
```

在已设置 `$baseUrl` 的终端执行以下步骤。若本机端口冲突，调整示例两处端口。两个会话依次开启并同时保持活动，可在工具栏显示时核对两个独立窗口。

```powershell
function Invoke-GaiWindowTest([string]$operation, [hashtable]$payload) {
    $body = $payload | ConvertTo-Json -Depth 6 -Compress
    $result = Invoke-RestMethod "$baseUrl/browser/$operation" -Method Post -ContentType 'application/json' -Body $body
    if ($result.ok -eq $false) { throw $result.error }
    $result
}
$siteUrl = 'http://127.0.0.1:38127'
Invoke-GaiWindowTest open @{ sessionId = 91001; url = "$siteUrl/a.html" }
Invoke-GaiWindowTest open @{ sessionId = 91002; url = "$siteUrl/b.html" }
foreach ($id in 91001,91002) {
    $shot = Join-Path $env:TEMP "gai-window-$id.png"
    Invoke-GaiWindowTest action @{ sessionId = $id; steps = @(@{ action = 'click'; selector = '#go' }); screenshotPath = $shot }
    Invoke-GaiWindowTest observe @{ sessionId = $id; mode = 'elements' }
}
```

核对两张截图和返回的 `snapshot`，按钮名称应分别为 `A done`、`B done`。在两个窗口都存在时连续显示、隐藏两轮，确认内容保持。隐藏后再单独执行下面的弹窗步骤。A 的返回 URL 应指向 `popup.html`，B 仍停留在原页。A 的原窗口可以归还池中。

```powershell
Invoke-GaiWindowTest action @{ sessionId = 91001; steps = @(@{ action = 'click'; selector = '#popup' }); screenshotPath = (Join-Path $env:TEMP 'gai-popup.png') }
Invoke-GaiWindowTest observe @{ sessionId = 91001; mode = 'elements' }
Invoke-GaiWindowTest observe @{ sessionId = 91002; mode = 'elements' }
```

完成或中途失败后，关闭两个测试会话。重复三轮对比窗口句柄和新页面，再在 Python 终端按 Ctrl+C 停止临时站点。测试页面和截图保存在系统临时目录。

```powershell
Invoke-GaiWindowTest close @{ sessionId = 91001 }
Invoke-GaiWindowTest close @{ sessionId = 91002 }
```

### 9.3 桌面验收和变更记录

从启动 Node **之前**开始观察，直到最后一个任务归还窗口。建议录制桌面，同时按时间记录目标进程的 HWND、标题是否已设置、`IsWindowVisible`、`GetWindowRgn`、扩展样式、前台 HWND 和工具栏意图。包括尚无标题的窗口。采样可能漏掉极短的变化，必要时在浏览器回调内加临时日志交叉验证。

| 场景 | 验收条件 |
| --- | --- |
| 冷启动、热启动 | 探测和正式浏览器均无可见内容闪现，无意外抢焦点或任务栏闪动 |
| 隐藏时两个任务点击、截图、打开弹窗 | 操作成功，截图有内容，对应桌面窗口仍受遮挡 |
| 显示、隐藏、再次显示 | 点击一次显示后 `GetForegroundWindow()` 应指向浏览器，无需再点任务栏。最小化后再次点击应隐藏窗口。原 HWND、输入和滚动位置保持不变 |
| 两个任务同时归还并重新分配 | 空闲窗口可复用，工作页为新 Page，任务间没有串页 |
| 关闭某个窗口、手动导航空闲页 | 不再使用失效句柄，不接管用户已导航的页面 |
| 浏览器重启、Node 重启、重新连接旧服务 | 重新核对 PID、状态文件、能力和工具栏意图，不沿用过期就绪标记 |

基线联调覆盖了冷启动探测、三轮双窗口操作和截图、第三个弹窗、Godot 工具栏两轮切换、同一服务内重启浏览器和旧版健康响应。表中其他场景是后续验收要求。将每次升级的版本、实际启动路径、健康响应、首个异常时间点和复现步骤附在变更记录中，便于定位首次失效的版本。

### 9.4 恢复和回滚

1. 先保留现场，记录服务 PID、实际程序路径、发行版本、日志和用户目录。确认窗口里没有未保存的工作，再正常停止对应的 GAI 和 WebServer。
2. 怀疑私有缓存损坏时，只将已确认的 `web/.cache/camoufox/<摘要>` 目录改名留存，重启让它重新生成。不要编辑硬链接文件，不要清空官方安装、整个缓存或用户目录。
3. 若重新生成仍失败，对比旧版脚本和发行包。回到已验证的项目版本及匹配的依赖锁文件，重新安装依赖。必要时将测试环境的 `CAMOUFOX_EXECUTABLE_PATH` 指向已验证的完整官方发行目录中的程序，避免把私有缓存再当成源目录。跨浏览器版本测试使用独立用户目录。
4. 重启 Node 后重新查询能力、复测冷启动和工具栏。已运行的浏览器不会热加载仓库里的 `.cfg`。如果临时依靠 C++ 回退，应在版本记录中明确标注仍有闪现风险。

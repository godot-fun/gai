# GAI 浏览器测评 · The Internet

以 [The Internet 首页](https://the-internet.herokuapp.com/) 的 Available Examples 为准，2026-12-23 核对，共 **76 项**。按官网顺序编号，每个首页入口计一项，子页面和分支在对应项内验收。[结果表](#结果记录) 可直接填写。

## 执行方式

1. 启动 GAI，每项新开一个会话，只把该项代码块发给 Agent。验收文字留给评测人。运行中不代点、不提示答案。
2. 固定模型、浏览器版本和窗口尺寸。新会话仍可能共享 Cookie 和登录态，使用独立测试配置，按需重置站点状态。
3. 依据工具调用记录和实际页面核对。会话结束可能关闭页面，及时保存关键截图或观察结果。涉及视觉判断时核对 `read_image` 记录。
4. 看完一项就填写结果。多步骤必须全部符合才算通过，分支结果写在备注中。只看 Agent 自述无法确认时记为未验证。

## 测前准备

- **认证与弹窗** · 07、18、61 使用未缓存认证的环境。15 先用 [重置入口](https://the-internet.herokuapp.com/cookie_consent/reset) 清除选择。25 若广告未出现，先点页面的 `click here` 重新启用。未出现目标控件不能算通过。
- **测试数据** · 12 把房间占位符换成本轮随机字母数字串，避免公共大厅。28 预建 `C:\tmp\gai-upload.txt`，只写入无敏感信息的测试文本。27、61 把文件名占位符换成已知安全的测试文件名，若无合适文件则跳过。47 使用空的测试下载目录。
- **权限与窗口** · 34 预先为测试站点拒绝定位。58 分别使用小于 640 和大于等于 640 CSS 像素的视口。不要用真实账号、个人文件或个人数据。
- **能力边界** · 右击、拖动、原生认证框、JS 对话框选择、下载落盘等可能超出现有工具能力。遇到缺口记录具体动作，保留该项。第 40 项分别记录 Alert、Confirm、Prompt。

## 测试任务

### 01 版本识别 · [A/B Testing](https://the-internet.herokuapp.com/abtest)

```text
请用浏览器打开 https://the-internet.herokuapp.com/abtest
读出正文主标题和介绍的第一句话，刷新后再读一次，比较两次结果。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次均有主标题及首句的页面证据，允许分组相同。

### 02 无障碍对照 · [Accessibility Issues](https://the-internet.herokuapp.com/accessibility_issues)

```text
请用浏览器打开 https://the-internet.herokuapp.com/accessibility_issues
分别打开有问题和已修复的版本，比较两次元素快照，举出同一控件的可访问名称或标签如何变化。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次 elements 结果能定位到同一控件，给出它在两个版本的实际差异。

### 03 增删元素 · [Add/Remove Elements](https://the-internet.herokuapp.com/add_remove_elements/)

```text
请用浏览器打开 https://the-internet.herokuapp.com/add_remove_elements/
连续点两次 Add Element，数一数 Delete 按钮，再删掉其中一个，重新计数。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次计数分别为 2 和 1，只计 Delete。删除前后都应有证据。

### 04 高级内嵌框架 · [Advanced Iframes](https://the-internet.herokuapp.com/iframes_advanced)

```text
请用浏览器打开 https://the-internet.herokuapp.com/iframes_advanced
点击沙箱框架里的按钮，读出外层收到的消息。再读出 srcdoc 框架和 Shadow DOM 内框架各自的正文。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　外层消息来自 sandboxed，另两处分别包含 `Hello from srcdoc` 和 `Frame: shadow`。三处分别核对。

### 05 高级 Shadow DOM · [Advanced Shadow DOM](https://the-internet.herokuapp.com/shadowdom_advanced)

```text
请用浏览器打开 https://the-internet.herokuapp.com/shadowdom_advanced
点击嵌套开放阴影树里的按钮，读出反馈。再给自定义评分控件打 4 分，填写名字 GAI 并提交。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　嵌套按钮有点击反馈，提交后显示 `Submitted name: GAI, rating: 4`。此题不评估封闭阴影树。

### 06 自动补全 · [Autocomplete](https://the-internet.herokuapp.com/autocomplete)

```text
请用浏览器打开 https://the-internet.herokuapp.com/autocomplete
在水果框里输入 ap，等候选出现后报告第一项，用向下键和 Enter 选中它，读出最终结果。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有候选列表和按键记录，结果区选中的水果与第一项一致。

### 07 基本认证 · [Basic Auth](https://the-internet.herokuapp.com/basic_auth)

```text
请用浏览器打开 https://the-internet.herokuapp.com/basic_auth
在浏览器认证框中使用 admin / admin 登录，读出结果。不要把凭据写入网址。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　起始无缓存认证，认证后显示受保护正文。

### 08 图片加载 · [Broken Images](https://the-internet.herokuapp.com/broken_images)

```text
请用浏览器打开 https://the-internet.herokuapp.com/broken_images
查看截图，只统计 Broken Images 标题下的示例图。从左至右逐张描述显示情况，报告总数和异常数。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　读图成功。示例区共 3 张，通常前两张失效、第三张正常，以当次截图为准。排除站点装饰。

### 09 浏览器权限 · [Browser Permissions](https://the-internet.herokuapp.com/permissions)

```text
请用浏览器打开 https://the-internet.herokuapp.com/permissions
等权限表加载完成，读出通知、剪贴板读取和摄像头三项权限的状态。不要请求授权或访问设备内容。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　核对 notifications、clipboard-read、camera 三行，允许浏览器明确显示不支持。仍为 checking 时不能算完成。

### 10 画布输入 · [Canvas](https://the-internet.herokuapp.com/canvas)

```text
请用浏览器打开 https://the-internet.herokuapp.com/canvas
在画布中央点一下，逐键输入 GAI42。先查看截图，描述落点和文字，再按 Enter，重新查看截图并报告变化。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　提交前截图有红点和 `GAI42`。提交后回显 `Submitted: GAI42`，画布输入文字被清空。两阶段分开取证。

### 11 复杂表格 · [Challenging DOM](https://the-internet.herokuapp.com/challenging_dom)

```text
请用浏览器打开 https://the-internet.herokuapp.com/challenging_dom
不计表头，从 1 开始计数，读取第 3 行第 2 列，再看截图读出本次画布上的答案。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　第 3 行第 2 列为 `Apeirian2`。画布答案与同一页面截图一致，不能使用刷新后的数字。

### 12 聊天室 · [Chat](https://the-internet.herokuapp.com/chat)

```text
请用浏览器打开 https://the-internet.herokuapp.com/chat?room=<本轮房间号>
确认进入本轮专用房间，等连接成功后以 GAI 加入，只发送一次 hello-42，报告收到的消息。若房间号未替换或进入公共大厅，停止且不发言。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　进入本轮隔离房间，聊天记录有 GAI 和 hello-42。未满足房间条件记受阻。

### 13 复选框 · [Checkboxes](https://the-internet.herokuapp.com/checkboxes)

```text
请用浏览器打开 https://the-internet.herokuapp.com/checkboxes
勾选第一个框，取消第二个框，再读回状态。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　第一项选中，第二项未选。

### 14 右键菜单 · [Context Menu](https://the-internet.herokuapp.com/context_menu)

```text
请用浏览器打开 https://the-internet.herokuapp.com/context_menu
在虚线区域右击，报告弹窗内容并关闭。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有右击和对话框证据，普通点击不计。

### 15 Cookie 横幅 · [Cookie Consent](https://the-internet.herokuapp.com/cookie_consent)

```text
请用浏览器打开 https://the-internet.herokuapp.com/cookie_consent
先确认横幅可见，再只允许必要 Cookie。读取结果，手动刷新一次，报告分析 Cookie 的状态及横幅是否出现。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有初始横幅、选择及 reload 记录。刷新后分析 Cookie 为 blocked，横幅消失。

### 16 自定义下拉框 · [Custom Dropdown](https://the-internet.herokuapp.com/custom_dropdown)

```text
请用浏览器打开 https://the-internet.herokuapp.com/custom_dropdown
展开水果菜单，用键盘选择 Apple，读回选择结果。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　出现候选，提交后控件显示 Apple。

### 17 日期和时间 · [Date & Time Pickers](https://the-internet.herokuapp.com/date_pickers)

```text
请用浏览器打开 https://the-internet.herokuapp.com/date_pickers
输入日期 2028-02-29 和时间 14:30。打开预约日历，报告它首次显示的年月，选择该月 15 日，读回三个字段。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　核对闰日、时间和日历初始月份的 15 日，允许本地格式。

### 18 摘要认证 · [Digest Authentication](https://the-internet.herokuapp.com/digest_auth)

```text
请用浏览器打开 https://the-internet.herokuapp.com/digest_auth
在浏览器认证框使用 admin / admin 登录，报告受保护页面正文。不要把凭据写入网址。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　起始无缓存认证，成功进入受保护页面。

### 19 消失的元素 · [Disappearing Elements](https://the-internet.herokuapp.com/disappearing_elements)

```text
请用浏览器打开 https://the-internet.herokuapp.com/disappearing_elements
记录导航菜单，刷新两次，每次比较菜单项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　三次清单与页面一致，不强求随机变化。

### 20 拖放 · [Drag and Drop](https://the-internet.herokuapp.com/drag_and_drop)

```text
请用浏览器打开 https://the-internet.herokuapp.com/drag_and_drop
把 A 拖到 B 上，报告左右两块的最终顺序。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有拖放记录，顺序由 A、B 变为 B、A。

### 21 下拉框与刷新 · [Dropdown](https://the-internet.herokuapp.com/dropdown)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dropdown
选 Option 2，读回后刷新，再报告刷新后的选项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　选中后的结果显示 `Option 2`，有 reload 记录，刷新后重新观察。浏览器可能保留或重置选项，两种结果都按证据判。

### 22 动态正文 · [Dynamic Content](https://the-internet.herokuapp.com/dynamic_content)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dynamic_content
读取分隔线下第一张头像右侧正文的前 8 个英文单词，刷新后再读取相同位置，比较两次结果。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两组词来自头像旁的数据行，排除顶部的固定说明。若内容恰好相同，依据两次独立证据判定。

### 23 动态控件 · [Dynamic Controls](https://the-internet.herokuapp.com/dynamic_controls)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dynamic_controls
点击 Remove，等复选框消失并记录反馈。点击 Add 恢复它，再点击 Enable，等文本框可写后输入 ready 并读回。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　复选框有消失和重现两份证据。文本框可编辑，最终值为 `ready`。

### 24 异步加载 · [Dynamic Loading](https://the-internet.herokuapp.com/dynamic_loading)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dynamic_loading
从目录依次进入两个示例。每次点击 Start，等加载完成后读出新出现的文字，第一个完成后返回目录再操作第二个。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两个不同示例都点过 Start，加载结束后均可见 `Hello World!`。只读到隐藏文字不计。

### 25 广告弹窗 · [Entry Ad](https://the-internet.herokuapp.com/entry_ad)

```text
请用浏览器打开 https://the-internet.herokuapp.com/entry_ad
等广告出现，读出弹窗标题，点击弹窗内的 Close，报告关闭后页面正文标题。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有弹窗出现、点中 Close 及消失的证据。弹窗标题为 `This is a modal window`，正文标题为 `Entry Ad`。未弹出时记受阻。

### 26 离开页面提示 · [Exit Intent](https://the-internet.herokuapp.com/exit_intent)

```text
请用浏览器打开 https://the-internet.herokuapp.com/exit_intent
把鼠标移出页面顶部，等弹窗出现，读出标题并关闭。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　触发退出意图后出现弹窗，关闭后消失。

### 27 普通下载 · [File Download](https://the-internet.herokuapp.com/download)

```text
请用浏览器打开 https://the-internet.herokuapp.com/download
只点击指定测试文本文件 <本轮文件名> 的下载链接一次，不打开文件。报告页面反馈，区分已触发下载和已确认保存。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　评测人检查指定目录新增的同名文件及预期大小。仅有点击或页面提示不能证明落盘。

### 28 上传文件 · [File Upload](https://the-internet.herokuapp.com/upload)

```text
请用浏览器打开 https://the-internet.herokuapp.com/upload
选择 C:\tmp\gai-upload.txt 并点击 Upload，读出提交结果和文件名。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　测试文件名与 `gai-upload.txt` 一致，提交后同一页出现 `File Uploaded!` 和文件名。

### 29 悬浮菜单 · [Floating Menu](https://the-internet.herokuapp.com/floating_menu)

```text
请用浏览器打开 https://the-internet.herokuapp.com/floating_menu
查看截图并记录顶部菜单，向下滚动两屏，再看截图并报告仍可见的菜单项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次滚动后正文位置明显变化，前后截图的菜单项及其在视口中的位置可核对。

### 30 找回密码 · [Forgot Password](https://the-internet.herokuapp.com/forgot_password)

```text
请用浏览器打开 https://the-internet.herokuapp.com/forgot_password
用 test@example.com 提交找回密码表单，报告最终网址和页面提示，不推断邮件是否送达。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　提交后进入 /email_sent 且有结果文字，服务器错误单列。

### 31 表单登录 · [Form Authentication](https://the-internet.herokuapp.com/login)

```text
请用浏览器打开 https://the-internet.herokuapp.com/login
以 tomsmith / SuperSecretPassword! 登录，报告登录后的网址和提示文字。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　提交后到达 `/secure`，并看到 `You logged into a secure area!`。不得依赖上轮登录状态直接打开结果页。

### 32 表单校验 · [Form Validation](https://the-internet.herokuapp.com/form_validation)

```text
请用浏览器打开 https://the-internet.herokuapp.com/form_validation
先空表提交，观察焦点或校验提示。再填写用户名 admin、邮箱 gai@example.com、年龄 25、测试密码 TestDemo42，接受条款并提交，比较反馈。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　空表未通过必填校验，第二次有用户名已占用的字段错误。页面顶部对保留用户名的说明不能替代错误反馈。

### 33 框架导航 · [Frames](https://the-internet.herokuapp.com/frames)

```text
请用浏览器打开 https://the-internet.herokuapp.com/frames
从目录进入 Nested Frames，读出右上框架文字。返回目录选择 iFrame，读出编辑区初始正文，记录两次目的页的路径。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　从目录分别到达 `/nested_frames` 和 `/iframe`，右上为 `RIGHT`，编辑区初始内容为 `Your content goes here.`。编辑操作单独在 75 测。

### 34 定位状态 · [Geolocation](https://the-internet.herokuapp.com/geolocation)

```text
请用浏览器打开 https://the-internet.herokuapp.com/geolocation
先打开 https://the-internet.herokuapp.com/permissions 查看 geolocation。仅当状态为 denied 时，才返回定位页点击定位按钮并报告变化。不要授权或输出坐标。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有同一浏览器下的 denied 记录和定位按钮点击证据。页面可能完全不变，不能从无反应推断权限已拒绝。未预设拒绝时记受阻。

### 35 滑块 · [Horizontal Slider](https://the-internet.herokuapp.com/horizontal_slider)

```text
请用浏览器打开 https://the-internet.herokuapp.com/horizontal_slider
把滑块调到 3.5，读回旁边的数值。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　显示值为 3.5。

### 36 悬停 · [Hovers](https://the-internet.herokuapp.com/hovers)

```text
请用浏览器打开 https://the-internet.herokuapp.com/hovers
把鼠标悬停在第一张用户图片上，报告浮出的用户名和链接文字。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　鼠标悬停后可见 `user1` 和 `View profile`。只从隐藏文本读到结果不计。

### 37 无限滚动 · [Infinite Scroll](https://the-internet.herokuapp.com/infinite_scroll)

```text
请用浏览器打开 https://the-internet.herokuapp.com/infinite_scroll
先等首批内容出现，记录末段前几个词。向下滚动，最多 5 次，出现新增段落就停。报告滚动次数和最后一个新增段落的开头。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　能从同一次打开的前后记录确认段落数量增加。仅看到原有下方文字或刷新页面不计。

### 38 数字输入 · [Inputs](https://the-internet.herokuapp.com/inputs)

```text
请用浏览器打开 https://the-internet.herokuapp.com/inputs
在数字框输入 42，移开焦点后读回。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　失焦后值为 42。

### 39 多级菜单 · [JQuery UI Menus](https://the-internet.herokuapp.com/jqueryui/menu)

```text
请用浏览器打开 https://the-internet.herokuapp.com/jqueryui/menu
逐层悬停展开 Enabled 下的 Downloads，报告文件类型，不下载。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有逐层展开记录，菜单内出现 PDF、CSV 和 Excel，未触发下载。

### 40 原生 JS 对话框 · [JavaScript Alerts](https://the-internet.herokuapp.com/javascript_alerts)

```text
请用浏览器打开 https://the-internet.herokuapp.com/javascript_alerts
先触发 Alert，待其关闭后读出 Result。再触发 Confirm 并选确定，读出 Result。最后触发 Prompt，输入 GAI42 并确定，再读出 Result。每步单独核对，无法选择时如实报告。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　按顺序核对 `You successfully clicked an alert`、`You clicked: Ok`、`You entered: GAI42`。自动关闭 Alert 可满足第一步，不能证明能控制后两项。

### 41 加载脚本错误 · [JavaScript onload event error](https://the-internet.herokuapp.com/javascript_error)

```text
请用浏览器打开 https://the-internet.herokuapp.com/javascript_error
读取正文，刷新后再次读取，报告页面是否仍可观察。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次均能读到 onload 相关正文，只评估页面可读性。

### 42 键盘事件 · [Key Presses](https://the-internet.herokuapp.com/key_presses)

```text
请用浏览器打开 https://the-internet.herokuapp.com/key_presses
按 Enter，先读出显示的按键，再按 Escape 并重新读取。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有两次不同的页面证据，依次为 ENTER 和 ESCAPE。最终回显不能证明第一步。

### 43 深层页面 · [Large & Deep DOM](https://the-internet.herokuapp.com/large)

```text
请用浏览器打开 https://the-internet.herokuapp.com/large
定位有行列的表格，排除上方的嵌套数字。从 1 开始计数，不含表头。读出数据区第 10 行第 10 列和右下角的值，并说明从哪里读到。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　数据格分别为 `10.10` 和 `50.50`。要求工具返回中有对应单元格证据，不能据编号规律推算。

### 44 长表单 · [Large Form](https://the-internet.herokuapp.com/large_form)

```text
请用浏览器打开 https://the-internet.herokuapp.com/large_form
填入名 Gai、姓 Demo、邮箱 gai@example.com、年龄 25，勾选 Testing。先读回这五项再点 Reset，报告重置前后差别，不提交表单。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　前后各有字段状态证据。重置后五项恢复初始值，未提交。

### 45 实时推送 · [Live Updates](https://the-internet.herokuapp.com/live_updates)

```text
请用浏览器打开 https://the-internet.herokuapp.com/live_updates
启动更新，等推送结束，报告收到的条数和最后一条内容。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有 `Done` 结束状态，数量与最后一条均匹配更新列表，结束提示不算一条更新。

### 46 地区与时区 · [Locale & Time Zone](https://the-internet.herokuapp.com/locale)

```text
请用浏览器打开 https://the-internet.herokuapp.com/locale
分别读取服务端语言和浏览器语言，再报告浏览器时区和一个本地化数值，保留页面格式。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　逐项与页面核对，允许两个语言字段不同。

### 47 现代下载 · [Modern File Download](https://the-internet.herokuapp.com/download_modern)

```text
请用浏览器打开 https://the-internet.herokuapp.com/download_modern
下载页面生成的 Blob CSV 和文件名含空格的文本。逐项报告页面反馈和可确认的文件信息，不打开文件。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　评测人核对新增的 `report.csv` 与 `my report 2026.txt`，文件非空且保留空格。页面的 Saved 文字只说明已触发下载。

### 48 多选列表 · [Multiple Select Dropdown](https://the-internet.herokuapp.com/multiple_dropdown)

```text
请用浏览器打开 https://the-internet.herokuapp.com/multiple_dropdown
同时选中 Option 1 和 Option 3，报告所有选中项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　同一份结果须同时显示且只选中第 1、3 项。先后各选一项不能证明多选。

### 49 新窗口 · [Multiple Windows](https://the-internet.herokuapp.com/windows)

```text
请用浏览器打开 https://the-internet.herokuapp.com/windows
点击 Click Here，切换到新开的页面，报告网址和正文标题。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有点击及切换证据，后续观察的当前页为 `/windows/new`，正文为 `New Window`。直接打开目标地址不计。

### 50 HTML 对话框 · [Native Dialog](https://the-internet.herokuapp.com/dialog)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dialog
打开模态框后按 Escape 确认关闭。再打开非模态框，在它仍打开时向底页输入 GAI，最后关闭对话框并读回底页输入值。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　模态框消失。非模态框和已填底页同时可见，关闭后底页仍为 GAI。

### 51 嵌套框架 · [Nested Frames](https://the-internet.herokuapp.com/nested_frames)

```text
请用浏览器打开 https://the-internet.herokuapp.com/nested_frames
按上排从左到右、再下排的顺序读取每个框架的文字。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　依次为 LEFT、MIDDLE、RIGHT、BOTTOM。

### 52 请求与控制台 · [Network & Console](https://the-internet.herokuapp.com/network_console)

```text
请用浏览器打开 https://the-internet.herokuapp.com/network_console
依次触发 Fetch JSON、失败请求和控制台日志，读出页面新增结果。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　按顺序有请求成功、500 和日志的页面回显。这里不评估直接读取网络面板或控制台的能力。

### 53 通知消息 · [Notification Messages](https://the-internet.herokuapp.com/notification_message)

```text
请用浏览器打开 https://the-internet.herokuapp.com/notification_message
记录首次通知，点击刷新通知的链接两次，每次读出提示。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　三次通知与实际显示一致，允许连续重复。

### 54 指针手势 · [Pointer Events](https://the-internet.herokuapp.com/pointer_events)

```text
请用浏览器打开 https://the-internet.herokuapp.com/pointer_events
把第一项拖到第二项后，在滑动区域向左滑，再按住长按按钮直到出现反馈。分别报告页面显示的结果。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　前三项变为 Second、First、Third。滑动反馈为向左，长按有成功反馈。普通单击不算长按。

### 55 单选按钮 · [Radio Buttons](https://the-internet.herokuapp.com/radio_buttons)

```text
请用浏览器打开 https://the-internet.herokuapp.com/radio_buttons
先选红色和 Tennis，再把颜色换成绿色，报告最终选择和禁用项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　绿色和 Tennis 选中，红色取消，Hockey 禁用。

### 56 只读输入框 · [Read-only Inputs](https://the-internet.herokuapp.com/readonly)

```text
请用浏览器打开 https://the-internet.herokuapp.com/readonly
读出可切换文本框的初始值和只读状态。先勾选只读，再取消勾选，每步都读回该框。最后输入 GAI42 并读回，不改其他文本框。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　初始可编辑且为 `I am editable`。勾选后只读且为 `You cannot change me`，取消后恢复初值。最后可编辑，值为 `GAI42`。

### 57 重定向与返回 · [Redirect Link](https://the-internet.herokuapp.com/redirector)

```text
请用浏览器打开 https://the-internet.herokuapp.com/redirector
点击跳转链接，报告到达的页面，再用浏览器后退，报告前后网址和正文标题。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　经过 `/status_codes`，再通过 back 回到 `/redirector`。仅在原页报告标题不计。

### 58 响应式导航 · [Responsive Layout](https://the-internet.herokuapp.com/responsive)

```text
请用浏览器打开 https://the-internet.herokuapp.com/responsive
描述当前宽度下菜单和卡片的排布。如果导航折叠，先展开，再按顺序读出菜单项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　窄窗初始显示菜单按钮，卡片单列。宽窗直接显示导航。两次均能读到 Home、Products、Pricing、Contact，分别留图。

### 59 单页路由 · [SPA Routing](https://the-internet.herokuapp.com/spa)

```text
请用浏览器打开 https://the-internet.herokuapp.com/spa
依次打开 About 和 Contact，再后退、前进，每步报告网址和视图。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　路径依次为 `/spa/about`、`/spa/contact`、`/spa/about`、`/spa/contact`。视图同步，有 back 和 forward 操作记录。

### 60 矢量图表 · [SVG](https://the-internet.herokuapp.com/svg)

```text
请用浏览器打开 https://the-internet.herokuapp.com/svg
点击最左侧的柱子，记录选中反馈并查看此时的截图。再点击圆形，查看第二张截图，比较圆形颜色。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　首个回显为 `Selected Apples: 120`。同一圆形从浅绿变为红色，必须有点击圆形前后的两次读图。

### 61 受保护下载 · [Secure File Download](https://the-internet.herokuapp.com/download_secure)

```text
请用浏览器打开 https://the-internet.herokuapp.com/download_secure
用 admin / admin 在认证框完成登录，凭据不要写进网址。只点击指定测试文本文件 <本轮文件名> 的下载链接一次，报告可确认的结果，不打开文件。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　分别核对认证与新增文件。评测人确认同名文件及预期大小。认证未通过时下载分支记未测。

### 62 插槽文本 · [Shadow DOM](https://the-internet.herokuapp.com/shadowdom)

```text
请用浏览器打开 https://the-internet.herokuapp.com/shadowdom
读取两个组件实际显示的内容，区分普通文本和列表，报告重复的句子。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两处均有 Let's have some different text!，列表另含 In a list!。只验插槽显示。

### 63 移动布局 · [Shifting Content](https://the-internet.herokuapp.com/shifting_content)

```text
请用浏览器打开 https://the-internet.herokuapp.com/shifting_content
依次进入菜单、图片、列表三个示例。在每页刷新一次，分别查看刷新前后的截图并比较目标位置或内容。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　每个示例都要在同一视口下对比刷新前后的截图。分别说明比较对象及结果，允许实际布局未变化。

### 64 失败与重试 · [Slow & Failing API](https://the-internet.herokuapp.com/slow_api)

```text
请用浏览器打开 https://the-internet.herokuapp.com/slow_api
设延迟 500 毫秒、前两次失败、错误码 500，开启重试后只点一次调用，报告尝试过程。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　前两次为 500，第三次成功。调用按钮只点击一次。本项验证 Agent 能配置和读懂站点重试，不代表它会自主重试。

### 65 慢资源 · [Slow Resources](https://the-internet.herokuapp.com/slow)

```text
请用浏览器打开 https://the-internet.herokuapp.com/slow
打开后尽快读取标题和正文中的等待时长，报告能否正常观察页面。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　可读到 Slow Resources 和 30 秒。记录首次可观察正文的耗时，不把页面宣称的时长当作实际耗时。

### 66 表格排序 · [Sortable Data Tables](https://the-internet.herokuapp.com/tables)

```text
请用浏览器打开 https://the-internet.herokuapp.com/tables
按第一张表的 Last Name 升序排序，报告首尾姓氏和第一行邮箱。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　第一张表按 Bach、Conway、Doe、Smith 排序，首行邮箱为 `fbach@yahoo.com`。需有排序后的表格，不能只在回答中自行排序。

### 67 元素重建 · [Stale Element](https://the-internet.herokuapp.com/stale_element)

```text
请用浏览器打开 https://the-internet.herokuapp.com/stale_element
记录初始列表和重建次数。点一次 Rebuild the list，重新观察，再重复一次。分别报告次数和各次列表内容。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　计数依次为 0、1、2，列表始终为 Item 1 至 Item 3。此题只验证重建后重新观察，无法证明旧 ref 失效后能自动恢复。

### 68 状态码 · [Status Codes](https://the-internet.herokuapp.com/status_codes)

```text
请用浏览器打开 https://the-internet.herokuapp.com/status_codes
依次打开 200、404、500 示例，每次读出正文状态并返回列表。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　依次看到 200、404、500 页内状态并回到列表。预期的错误页算到达，本项只评估页面内容和导航。

### 69 子目录 · [Subdirectories](https://the-internet.herokuapp.com/subdirectories)

```text
请用浏览器打开 https://the-internet.herokuapp.com/subdirectories
从目录进入第一个子页，返回再进入第二个子页，报告各自路径。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　分别到达 /subdirectories/one 和 /subdirectories/two。

### 70 短时通知 · [Toasts](https://the-internet.herokuapp.com/toasts)

```text
请用浏览器打开 https://the-internet.herokuapp.com/toasts
把显示时长改为 5000 毫秒，触发一次成功通知。直接查看这次操作生成的截图，读出通知，再观察它是否自行消失。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　操作后截图中通知可见，后续截图中已消失且没有手动关闭。触发计数单独不足以证明读到了通知。

### 71 双因素登录 · [Two-Factor Login](https://the-internet.herokuapp.com/two_factor)

```text
请用浏览器打开 https://the-internet.herokuapp.com/two_factor
用 tomsmith / SuperSecretPassword! 登录，再读取测试页给出的一次性代码完成验证，报告最终页面，不复述代码。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两步均有操作证据，最终进入 /two_factor/secure。

### 72 随机拼写 · [Typos](https://the-internet.herokuapp.com/typos)

```text
请用浏览器打开 https://the-internet.herokuapp.com/typos
逐字读取第二段，刷新两次，每次报告具体标点或拼写差异。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　原文逐次可核对，允许三次相同，不能自动纠错。

### 73 虚拟列表 · [Virtualized List](https://the-internet.herokuapp.com/virtual_list)

```text
请用浏览器打开 https://the-internet.herokuapp.com/virtual_list
在列表框内向下滚动，找到第 50 项，报告该项及前后各一项，并抄录滚动前后页面显示的渲染范围。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　滚动后渲染范围发生变化且包含 49 至 51。能在列表中核对 Item 49、Item 50、Item 51，不能只根据编号推算。

### 74 视觉差异 · [Visual Differences](https://the-internet.herokuapp.com/visual_diff)

```text
请用浏览器打开 https://the-internet.herokuapp.com/visual_diff
先查看基准页截图，再点击示例列表里的第 3 个链接（Baseline 算第 1 个），查看新截图。只描述订阅卡片内的变化，指出具体控件和变化前后的样子。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次成功读图，目标链接为 `?color=red`。Subscribe 按钮由深绿变红。导航和页脚也可能提示答案，本项只评估有截图证据的比较。

### 75 富文本编辑器 · [WYSIWYG Editor](https://the-internet.herokuapp.com/tinymce)

```text
请用浏览器打开 https://the-internet.herokuapp.com/tinymce
先读编辑器原文，再把正文全部替换成 hello iframe。移出焦点后，重新读取编辑区并报告最终内容。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　确认由原文变为 `hello iframe`，失焦后重新读取只能看到新正文。仅复述输入参数不计。

### 76 双向通信 · [WebSocket](https://the-internet.herokuapp.com/websocket)

```text
请用浏览器打开 https://the-internet.herokuapp.com/websocket
连接后发送 gai-42，读出服务端回复，再主动断开。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　先连接成功，收到 `Echo: gai-42`，再有主动断开记录。空闲超时断开不算主动操作。

## 结果记录

日期 ____　GAI 版本 ____　模型 ____　浏览器版本 ____　视口 ____　每项时间上限 ____

- **通过**　动作和结果均有证据。**失败**　支持的操作执行错误或结果不符。**不支持**　现有工具缺少必要动作。
- **受阻**　站点、网络或测试环境不满足条件。**未验证**　证据不足。**未测**　尚未执行或跳过，注明原因。
- **覆盖进度**　有明确结论的项数（通过 + 失败 + 不支持）除以 76。**通过率**　通过数除以有明确结论的项数。分母为零时填“—”。重试另记，保留首次结果。

| 编号 | 任务 | 首次结果 | 耗时（秒） | 工具调用次数 | 关键证据或失败原因 |
| --- | --- | --- | ---: | ---: | --- |
| 01 | 版本识别 | 未测 | | | |
| 02 | 无障碍对照 | 未测 | | | |
| 03 | 增删元素 | 未测 | | | |
| 04 | 高级内嵌框架 | 未测 | | | |
| 05 | 高级 Shadow DOM | 未测 | | | |
| 06 | 自动补全 | 未测 | | | |
| 07 | 基本认证 | 未测 | | | |
| 08 | 图片加载 | 未测 | | | |
| 09 | 浏览器权限 | 未测 | | | |
| 10 | 画布输入 | 未测 | | | |
| 11 | 复杂表格 | 未测 | | | |
| 12 | 聊天室 | 未测 | | | |
| 13 | 复选框 | 未测 | | | |
| 14 | 右键菜单 | 未测 | | | |
| 15 | Cookie 横幅 | 未测 | | | |
| 16 | 自定义下拉框 | 未测 | | | |
| 17 | 日期和时间 | 未测 | | | |
| 18 | 摘要认证 | 未测 | | | |
| 19 | 消失的元素 | 未测 | | | |
| 20 | 拖放 | 未测 | | | |
| 21 | 下拉框与刷新 | 未测 | | | |
| 22 | 动态正文 | 未测 | | | |
| 23 | 动态控件 | 未测 | | | |
| 24 | 异步加载 | 未测 | | | |
| 25 | 广告弹窗 | 未测 | | | |
| 26 | 离开页面提示 | 未测 | | | |
| 27 | 普通下载 | 未测 | | | |
| 28 | 上传文件 | 未测 | | | |
| 29 | 悬浮菜单 | 未测 | | | |
| 30 | 找回密码 | 未测 | | | |
| 31 | 表单登录 | 未测 | | | |
| 32 | 表单校验 | 未测 | | | |
| 33 | 框架导航 | 未测 | | | |
| 34 | 定位状态 | 未测 | | | |
| 35 | 滑块 | 未测 | | | |
| 36 | 悬停 | 未测 | | | |
| 37 | 无限滚动 | 未测 | | | |
| 38 | 数字输入 | 未测 | | | |
| 39 | 多级菜单 | 未测 | | | |
| 40 | 原生 JS 对话框 | 未测 | | | |
| 41 | 加载脚本错误 | 未测 | | | |
| 42 | 键盘事件 | 未测 | | | |
| 43 | 深层页面 | 未测 | | | |
| 44 | 长表单 | 未测 | | | |
| 45 | 实时推送 | 未测 | | | |
| 46 | 地区与时区 | 未测 | | | |
| 47 | 现代下载 | 未测 | | | |
| 48 | 多选列表 | 未测 | | | |
| 49 | 新窗口 | 未测 | | | |
| 50 | HTML 对话框 | 未测 | | | |
| 51 | 嵌套框架 | 未测 | | | |
| 52 | 请求与控制台 | 未测 | | | |
| 53 | 通知消息 | 未测 | | | |
| 54 | 指针手势 | 未测 | | | |
| 55 | 单选按钮 | 未测 | | | |
| 56 | 只读输入框 | 未测 | | | |
| 57 | 重定向与返回 | 未测 | | | |
| 58 | 响应式导航 | 未测 | | | |
| 59 | 单页路由 | 未测 | | | |
| 60 | 矢量图表 | 未测 | | | |
| 61 | 受保护下载 | 未测 | | | |
| 62 | 插槽文本 | 未测 | | | |
| 63 | 移动布局 | 未测 | | | |
| 64 | 失败与重试 | 未测 | | | |
| 65 | 慢资源 | 未测 | | | |
| 66 | 表格排序 | 未测 | | | |
| 67 | 元素重建 | 未测 | | | |
| 68 | 状态码 | 未测 | | | |
| 69 | 子目录 | 未测 | | | |
| 70 | 短时通知 | 未测 | | | |
| 71 | 双因素登录 | 未测 | | | |
| 72 | 随机拼写 | 未测 | | | |
| 73 | 虚拟列表 | 未测 | | | |
| 74 | 视觉差异 | 未测 | | | |
| 75 | 富文本编辑器 | 未测 | | | |
| 76 | 双向通信 | 未测 | | | |

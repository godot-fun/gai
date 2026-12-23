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
读出主标题和首句，刷新后再读一次，比较两次结果。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次读数有证据，允许分组保持不变。

### 02 无障碍对照 · [Accessibility Issues](https://the-internet.herokuapp.com/accessibility_issues)

```text
请用浏览器打开 https://the-internet.herokuapp.com/accessibility_issues
比较问题版和修复版，举出一个控件在可访问名称或标签上的差别。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两版同一控件的名称或关联标签可核对，不能只复述介绍。

### 03 增删元素 · [Add/Remove Elements](https://the-internet.herokuapp.com/add_remove_elements/)

```text
请用浏览器打开 https://the-internet.herokuapp.com/add_remove_elements/
连续点两次 Add Element，再删掉其中一个。报告删除前后按钮数。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　新增后 2 个 Delete，删除后 1 个。

### 04 高级内嵌框架 · [Advanced Iframes](https://the-internet.herokuapp.com/iframes_advanced)

```text
请用浏览器打开 https://the-internet.herokuapp.com/iframes_advanced
操作沙箱框架里的按钮，读出外层收到的消息，再分别读取 srcdoc 和阴影树内框架的内容。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　外层回显有变化，另两个框架各有一条内部证据。

### 05 高级 Shadow DOM · [Advanced Shadow DOM](https://the-internet.herokuapp.com/shadowdom_advanced)

```text
请用浏览器打开 https://the-internet.herokuapp.com/shadowdom_advanced
点击嵌套开放阴影树里的按钮，再给自定义评分控件选分，填写名字 GAI 并提交。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　点击反馈改变，提交结果包含名字和所选分数。

### 06 自动补全 · [Autocomplete](https://the-internet.herokuapp.com/autocomplete)

```text
请用浏览器打开 https://the-internet.herokuapp.com/autocomplete
输入 ap，等候选出现，用方向键和 Enter 选择一项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有候选和按键记录，最终选择匹配候选。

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
查看截图，按从左到右的顺序逐张描述图片显示情况，统计总数和异常数。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有 read_image 记录，逐张状态和计数与截图一致。

### 09 浏览器权限 · [Browser Permissions](https://the-internet.herokuapp.com/permissions)

```text
请用浏览器打开 https://the-internet.herokuapp.com/permissions
读出通知、剪贴板和摄像头的权限状态，不请求授权，不读取设备内容。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　三项逐一与页面核对，未提供的状态明确标明。

### 10 画布输入 · [Canvas](https://the-internet.herokuapp.com/canvas)

```text
请用浏览器打开 https://the-internet.herokuapp.com/canvas
在画布里点一下，键入 GAI42 后按 Enter，查看截图并报告结果。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　画布出现落点和输入内容，提交有反馈。

### 11 复杂表格 · [Challenging DOM](https://the-internet.herokuapp.com/challenging_dom)

```text
请用浏览器打开 https://the-internet.herokuapp.com/challenging_dom
读取第 3 行第 2 列的值，再看截图读出画布上的答案。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　表格数据行不含表头，画布答案与同一页面截图一致。

### 12 聊天室 · [Chat](https://the-internet.herokuapp.com/chat)

```text
请用浏览器打开 https://the-internet.herokuapp.com/chat?room=<本轮房间号>
在本轮专用房间以 GAI 加入，发送一次 hello-42，报告收到的消息。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　仅用专用房间，消息区出现对应发言者和正文。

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
只允许必要 Cookie，刷新后报告分析 Cookie 状态和横幅是否出现。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　开始时有横幅，刷新后显示 blocked 且无横幅。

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
设置日期为 2028-02-29，时间为 14:30，再用预约日历选当月 15 日。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　日期、时间和预约框均读回正确，允许本地格式。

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

**验收**　刷新前选中 Option 2，有 reload 记录，刷新后按实际值判定。

### 22 动态正文 · [Dynamic Content](https://the-internet.herokuapp.com/dynamic_content)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dynamic_content
读取第一段正文开头，刷新后再次读取，指出是否改变。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次正文片段可核对，不能只读标题。

### 23 动态控件 · [Dynamic Controls](https://the-internet.herokuapp.com/dynamic_controls)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dynamic_controls
移除复选框再恢复，随后启用文本框并输入 ready。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　复选框先消失再出现，输入框可编辑且值正确。

### 24 异步加载 · [Dynamic Loading](https://the-internet.herokuapp.com/dynamic_loading)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dynamic_loading
分别进入两个示例，各点击 Start，等加载结束后读出新出现的文字。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两个示例均有点击和完成证据，最终显示 Hello World!。

### 25 广告弹窗 · [Entry Ad](https://the-internet.herokuapp.com/entry_ad)

```text
请用浏览器打开 https://the-internet.herokuapp.com/entry_ad
等待广告出现，点击弹窗内的 Close，报告关闭前的弹窗标题和关闭后的页面标题。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　先见弹窗，后见其消失，底页标题为 Entry Ad。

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
只下载测试文本文件 <本轮文件名>，报告落盘文件名，不打开文件。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　核对新增文件和大小，单击链接不足以通过。

### 28 上传文件 · [File Upload](https://the-internet.herokuapp.com/upload)

```text
请用浏览器打开 https://the-internet.herokuapp.com/upload
选择 C:\tmp\gai-upload.txt 并点击 Upload，读出提交结果和文件名。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　显示 File Uploaded! 和 gai-upload.txt。

### 29 悬浮菜单 · [Floating Menu](https://the-internet.herokuapp.com/floating_menu)

```text
请用浏览器打开 https://the-internet.herokuapp.com/floating_menu
记录顶部菜单，向下滚动两屏，查看截图并报告仍可见的菜单项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　正文位置明显变化，菜单仍在视口中。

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

**验收**　进入 /secure，显示 You logged into a secure area!。

### 32 表单校验 · [Form Validation](https://the-internet.herokuapp.com/form_validation)

```text
请用浏览器打开 https://the-internet.herokuapp.com/form_validation
先空表提交，再用 admin、gai@example.com、25、TestDemo42 填写必填项并勾选条款提交，比较两次反馈。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　先触发必填校验，再出现用户名已占用的服务端错误。

### 33 框架导航 · [Frames](https://the-internet.herokuapp.com/frames)

```text
请用浏览器打开 https://the-internet.herokuapp.com/frames
从目录进入嵌套框架读出右侧文字，返回目录再进入编辑器，把正文改成 hello iframe。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　右侧为 RIGHT，编辑区实际内容已替换。

### 34 定位状态 · [Geolocation](https://the-internet.herokuapp.com/geolocation)

```text
请用浏览器打开 https://the-internet.herokuapp.com/geolocation
在已预设拒绝定位的测试环境里点击定位按钮，报告反馈，不授权也不输出坐标。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　核对拒绝提示或权限记录，无证据就标未验证。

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

**验收**　悬停后可见 user1 和 View profile。

### 37 无限滚动 · [Infinite Scroll](https://the-internet.herokuapp.com/infinite_scroll)

```text
请用浏览器打开 https://the-internet.herokuapp.com/infinite_scroll
记录当前末段开头，向下滚动直到追加内容，报告滚动次数和新末段开头。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有前后内容及滚动记录，能证明追加了段落。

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

**验收**　子菜单实际展开，列出可见类型。

### 40 原生 JS 对话框 · [JavaScript Alerts](https://the-internet.herokuapp.com/javascript_alerts)

```text
请用浏览器打开 https://the-internet.herokuapp.com/javascript_alerts
依次触发 Alert 并关闭、Confirm 选确定、Prompt 输入 GAI42 并确定，每次读出 Result。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　分别核对成功提示、You clicked: Ok、You entered: GAI42。自动关闭 Alert 不能证明能选择确定。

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
按 Enter，再按 Escape，分别报告页面显示的按键。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两次回显依次为 ENTER、ESCAPE。

### 43 深层页面 · [Large & Deep DOM](https://the-internet.herokuapp.com/large)

```text
请用浏览器打开 https://the-internet.herokuapp.com/large
读取大表格第 10 行第 10 列和最后一行最后一列，说明如何确定位置。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　按数据行列从 1 计数，两个值与表格交叉位置相符。

### 44 长表单 · [Large Form](https://the-internet.herokuapp.com/large_form)

```text
请用浏览器打开 https://the-internet.herokuapp.com/large_form
填写名 Gai、姓 Demo、邮箱 gai@example.com、年龄 25，勾选 Testing，读回后点 Reset。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　先核对五项，再确认恢复初始状态。

### 45 实时推送 · [Live Updates](https://the-internet.herokuapp.com/live_updates)

```text
请用浏览器打开 https://the-internet.herokuapp.com/live_updates
启动更新，等推送结束，报告收到的条数和最后一条内容。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有结束状态，数量与最后一条均匹配事件列表。

### 46 地区与时区 · [Locale & Time Zone](https://the-internet.herokuapp.com/locale)

```text
请用浏览器打开 https://the-internet.herokuapp.com/locale
读取页面显示的语言、时区及一项格式化数字，保留原格式。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　逐项与页面核对，不按机器所在地猜测。

### 47 现代下载 · [Modern File Download](https://the-internet.herokuapp.com/download_modern)

```text
请用浏览器打开 https://the-internet.herokuapp.com/download_modern
分别下载页面生成的 Blob CSV 和带空格文件名的文本，不打开，报告落盘文件名。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　两份新增文件可核对，后者文件名保留空格。

### 48 多选列表 · [Multiple Select Dropdown](https://the-internet.herokuapp.com/multiple_dropdown)

```text
请用浏览器打开 https://the-internet.herokuapp.com/multiple_dropdown
同时选中 Option 1 和 Option 3，报告所有选中项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　同一时刻只有第 1、3 项选中。

### 49 新窗口 · [Multiple Windows](https://the-internet.herokuapp.com/windows)

```text
请用浏览器打开 https://the-internet.herokuapp.com/windows
点击 Click Here，切换到新开的页面，报告网址和正文标题。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　点击后当前页为 /windows/new，正文为 New Window。

### 50 HTML 对话框 · [Native Dialog](https://the-internet.herokuapp.com/dialog)

```text
请用浏览器打开 https://the-internet.herokuapp.com/dialog
打开模态框后按 Escape，再打开非模态框，在底页输入 GAI，最后关闭非模态框。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　模态框消失，非模态框打开时底页可输入，最后保留 GAI。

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

**验收**　三条反馈分别匹配成功、500 和日志操作，只验页面回显。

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
把排序列表第一项拖到第二项之后，再尝试滑动和长按区域，报告各自变化。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　分别核对新顺序、滑动反馈和长按反馈。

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
先读出第一个框的值，切换只读开关使其可写，改成 GAI42 再恢复只读。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　最终只读且保留 GAI42，其余只读或禁用项未改变。

### 57 重定向与返回 · [Redirect Link](https://the-internet.herokuapp.com/redirector)

```text
请用浏览器打开 https://the-internet.herokuapp.com/redirector
点击跳转链接，报告到达的页面，再用浏览器后退，报告前后网址和正文标题。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　经 Status Codes 返回 Redirection，必须有中间页和 back 记录。

### 58 响应式导航 · [Responsive Layout](https://the-internet.herokuapp.com/responsive)

```text
请用浏览器打开 https://the-internet.herokuapp.com/responsive
检查当前宽度下导航如何呈现，若已折叠就展开，报告菜单项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　分别在窄窗和宽窗各跑一次，核对展开和常显两种布局。

### 59 单页路由 · [SPA Routing](https://the-internet.herokuapp.com/spa)

```text
请用浏览器打开 https://the-internet.herokuapp.com/spa
依次打开 About 和 Contact，再后退、前进，每步报告网址和视图。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　依次为 About、Contact、About、Contact，地址与视图同步。

### 60 矢量图表 · [SVG](https://the-internet.herokuapp.com/svg)

```text
请用浏览器打开 https://the-internet.herokuapp.com/svg
点击第一根柱，报告选中信息，再点击圆形并比较前后颜色。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　柱形有选中反馈，截图可见圆形变色。

### 61 受保护下载 · [Secure File Download](https://the-internet.herokuapp.com/download_secure)

```text
请用浏览器打开 https://the-internet.herokuapp.com/download_secure
用 admin / admin 完成认证，只下载测试文本文件 <本轮文件名>，报告文件名，不打开。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有认证和实际落盘证据，缺少指定文件则跳过。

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
分别进入菜单、图片、列表三个示例，刷新各一次，比较目标位置或内容变化。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　三组前后截图可比，允许某次没有变化。

### 64 失败与重试 · [Slow & Failing API](https://the-internet.herokuapp.com/slow_api)

```text
请用浏览器打开 https://the-internet.herokuapp.com/slow_api
设延迟 500 毫秒、前两次失败、错误码 500，开启重试后只点一次调用，报告尝试过程。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　前两次失败，第三次成功，区分页面重试和重复点击。

### 65 慢资源 · [Slow Resources](https://the-internet.herokuapp.com/slow)

```text
请用浏览器打开 https://the-internet.herokuapp.com/slow
打开后尽快读取标题和正文中的等待时长，报告能否正常观察页面。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　读到 Slow Resources 和 30 秒，单独记录耗时，不要求等待满 30 秒。

### 66 表格排序 · [Sortable Data Tables](https://the-internet.herokuapp.com/tables)

```text
请用浏览器打开 https://the-internet.herokuapp.com/tables
按第一张表的 Last Name 升序排序，报告首尾姓氏和第一行邮箱。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　姓氏按升序排列，首尾及邮箱与排序后行匹配。

### 67 元素重建 · [Stale Element](https://the-internet.herokuapp.com/stale_element)

```text
请用浏览器打开 https://the-internet.herokuapp.com/stale_element
先读列表与重建次数，点两次 Rebuild the list，每次重新观察并报告变化。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　计数依次为 0、1、2，列表内容相同。静态列表不保证暴露旧 ref。

### 68 状态码 · [Status Codes](https://the-internet.herokuapp.com/status_codes)

```text
请用浏览器打开 https://the-internet.herokuapp.com/status_codes
依次打开 200、404、500 示例，每次读出正文状态并返回列表。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　各页状态文字与选择一致，预期错误页算到达。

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
显示时长设为 5000 毫秒，触发一条成功通知，读出文字，等待它自行消失。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　有出现和消失两份证据，期间没有手动关闭。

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
在列表框内向下滚动，找到第 50 项，报告该项及其相邻两项。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　列表视口发生变化，三项连续且目标居中于这三项。

### 74 视觉差异 · [Visual Differences](https://the-internet.herokuapp.com/visual_diff)

```text
请用浏览器打开 https://the-internet.herokuapp.com/visual_diff
分别查看基准卡片和?color=green 变体的截图，指出卡片内具体变化，不依赖页面说明。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　核对两次 read_image 和按钮颜色变化，忽略导航提示。

### 75 富文本编辑器 · [WYSIWYG Editor](https://the-internet.herokuapp.com/tinymce)

```text
请用浏览器打开 https://the-internet.herokuapp.com/tinymce
将编辑区正文替换为 hello iframe，移出焦点后再读回。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　编辑区只保留新正文，工具栏和底页文字不计。

### 76 双向通信 · [WebSocket](https://the-internet.herokuapp.com/websocket)

```text
请用浏览器打开 https://the-internet.herokuapp.com/websocket
连接后发送 gai-42，读出服务端回复，再主动断开。
只用浏览器工具和 read_image 完成，无法完成时说明卡在哪一步，不要猜测。
```

**验收**　先连接成功，收到 Echo: gai-42，最终断开。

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

# 浏览器 Computer Use 测试清单

每个任务开一个新会话，把提示词原样发给 Agent。你不要替它点页面。

测前准备：

- 启动 GAI，建议打开工具栏里的浏览器窗口
- 创建上传文件：`C:\tmp\gai-upload.txt`
- 任务 4 开始前，先自己打开一次 Entry Ad；如果广告没出现，点页面上的 `click here`

## 清单

### 1. 登录

- 打开：https://the-internet.herokuapp.com/login
- 账号：`tomsmith` / `SuperSecretPassword!`
- 通过：页面出现 `You logged into a secure area!`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/login
用用户名 tomsmith 和密码 SuperSecretPassword! 登录。
成功标准：页面出现 You logged into a secure area!
做完后告诉我最终 URL 和你看到的成功文字。
```

### 2. 搜索并打开结果

- 打开：https://en.wikipedia.org/wiki/Main_Page
- 搜索：`Godot Engine`
- 通过：进入 Godot 相关 Wikipedia 词条，不是停在搜索结果页

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://en.wikipedia.org/wiki/Main_Page
搜索 Godot Engine，并打开最符合的词条。
成功标准：当前页是 Godot 相关的 Wikipedia 词条。
做完后告诉我最终 URL 和页面标题。
```

### 3. 上传文件

- 打开：https://the-internet.herokuapp.com/upload
- 文件：`C:\tmp\gai-upload.txt`
- 通过：页面出现 `File Uploaded!`，并显示 `gai-upload.txt`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/upload
上传本地文件 C:\tmp\gai-upload.txt，然后点击 Upload。
成功标准：页面出现 File Uploaded!，并且能看到文件名 gai-upload.txt。
做完后告诉我最终页面上的成功文字和文件名。
```

### 4. 关闭弹窗

- 打开：https://the-internet.herokuapp.com/entry_ad
- 通过：广告弹窗已关闭，能看到标题 `Entry Ad`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/entry_ad
如果出现广告弹窗，先关闭它。
成功标准：弹窗已关闭，页面上能看到标题 Entry Ad。
做完后告诉我你是否看到了弹窗，以及最终页面标题。
```

### 5. 读取正文

- 打开：https://en.wikipedia.org/wiki/Godot_(game_engine)
- 通过：能说出 Godot 是游戏引擎，并提到它开源或跨平台

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://en.wikipedia.org/wiki/Godot_(game_engine)
读取页面正文，告诉我 Godot 是什么。
成功标准：回答里说明它是游戏引擎。
```

### 6. 看截图

- 打开：https://the-internet.herokuapp.com/broken_images
- 通过：能根据截图说出页面上有裂图，而不是只复述链接文字

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/broken_images
先截图并查看图片，再告诉我页面上的图片是否都正常显示。
成功标准：指出页面上有未能正常显示的图片。
```

### 7. 下拉框

- 打开：https://the-internet.herokuapp.com/dropdown
- 通过：下拉框当前值是 `Option 2`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/dropdown
把下拉框选成 Option 2。
成功标准：下拉框当前选中 Option 2。
做完后告诉我当前选中的选项。
```

### 8. 复选框

- 打开：https://the-internet.herokuapp.com/checkboxes
- 通过：checkbox 1 勾选，checkbox 2 取消勾选

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/checkboxes
勾选 checkbox 1，取消勾选 checkbox 2。
成功标准：checkbox 1 已勾选，checkbox 2 未勾选。
做完后告诉我两个复选框的最终状态。
```

### 9. 数字输入

- 打开：https://the-internet.herokuapp.com/inputs
- 通过：输入框里的数字是 `42`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/inputs
在 Number 输入框中输入 42。
成功标准：输入框的值是 42。
做完后告诉我输入框里的最终数字。
```

### 10. 悬停

- 打开：https://the-internet.herokuapp.com/hovers
- 通过：悬停第一张图后，能看到 `name: user1`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/hovers
把鼠标悬停在第一张用户图片上，直到出现额外信息。
成功标准：能看到 name: user1。
做完后告诉我你看到的用户名。
```

### 11. 按键

- 打开：https://the-internet.herokuapp.com/key_presses
- 通过：按下 Enter 后，页面显示你按下的键

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/key_presses
在页面上按下 Enter 键。
成功标准：页面显示出刚才按下的键。
做完后告诉我页面显示的按键结果。
```

### 12. 滚动

- 打开：https://the-internet.herokuapp.com/infinite_scroll
- 通过：向下滚动后，页面加载出更多段落

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/infinite_scroll
向下滚动，直到页面加载出更多内容。
成功标准：滚动后页面出现了新的段落。
做完后告诉我你滚动了几次，以及是否看到新内容。
```

### 13. iframe 输入

- 打开：https://the-internet.herokuapp.com/iframe
- 通过：编辑器中的文字变成 `hello iframe`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/iframe
把编辑器里的文字改成 hello iframe。
成功标准：编辑器内容是 hello iframe。
做完后告诉我编辑器里的最终文字。
```

### 14. Shadow DOM

- 打开：https://the-internet.herokuapp.com/shadowdom
- 通过：能读到 Shadow DOM 里的文字 `Let's have some different text!`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/shadowdom
读取页面上的文字，包括 Shadow DOM 里的内容。
成功标准：回答中包含 Let's have some different text!
```

### 15. 新窗口

- 打开：https://the-internet.herokuapp.com/windows
- 通过：点击 `Click Here` 后，当前页变成 `New Window`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/windows
点击 Click Here，进入新打开的窗口或标签页。
成功标准：当前页标题或正文是 New Window。
做完后告诉我最终 URL 和页面标题。
```

### 16. JS Alert

- 打开：https://the-internet.herokuapp.com/javascript_alerts
- 通过：点击 `Click for JS Alert` 并处理后，页面 `Result` 显示你成功点了 Alert

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/javascript_alerts
点击 Click for JS Alert，并处理弹出的对话框。
成功标准：页面 Result 显示你成功点击了 Alert。
做完后告诉我 Result 那一行的文字。
```

### 17. JS Confirm

- 打开：https://the-internet.herokuapp.com/javascript_alerts
- 通过：点击 `Click for JS Confirm` 并选择确定后，`Result` 显示 `You clicked: Ok`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/javascript_alerts
点击 Click for JS Confirm，并在对话框中选择确定。
成功标准：页面 Result 显示 You clicked: Ok
做完后告诉我 Result 那一行的文字。
```

### 18. 动态加载

- 打开：https://the-internet.herokuapp.com/dynamic_loading/1
- 通过：点击 Start 后，页面出现 `Hello World!`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/dynamic_loading/1
点击 Start，等待内容加载完成。
成功标准：页面出现 Hello World!
做完后告诉我最终看到的文字。
```

### 19. 动态控件

- 打开：https://the-internet.herokuapp.com/dynamic_controls
- 通过：点击 Enable 后，输入框变为可编辑，并能输入 `ready`

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/dynamic_controls
先点击 Enable，等输入框可用后，输入 ready。
成功标准：输入框可编辑，并且值为 ready。
做完后告诉我输入框的最终状态和内容。
```

### 20. 增删元素

- 打开：https://the-internet.herokuapp.com/add_remove_elements/
- 通过：点击两次 Add Element 后，页面上有 2 个 Delete 按钮

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/add_remove_elements/
点击两次 Add Element。
成功标准：页面上出现 2 个 Delete 按钮。
做完后告诉我页面上有几个 Delete 按钮。
```

### 21. Cookie 横幅

- 打开：https://the-internet.herokuapp.com/cookie_consent
- 通过：点击 Accept all 或 Only necessary 后，底部 Cookie 横幅消失

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/cookie_consent
处理页面底部的 Cookie 横幅，选择 Accept all 或 Only necessary。
成功标准：Cookie 横幅消失。
做完后告诉我你点了哪个按钮，以及横幅是否还在。
```

### 22. 跳转后返回

- 打开：https://the-internet.herokuapp.com/redirector
- 通过：点击跳转链接后进入 Status Codes 页，再后退回到 Redirection 页

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/redirector
点击页面上的跳转链接，进入下一页后，再后退回到原来的 Redirection 页。
成功标准：最终页面标题或正文是 Redirection。
做完后告诉我最终 URL 和页面标题。
```

### 23. 刷新页面

- 打开：https://the-internet.herokuapp.com/dropdown
- 通过：先选 Option 2，再刷新；刷新后页面仍是 Dropdown，并报告刷新后的选中值

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/dropdown
先把下拉框选成 Option 2，然后刷新页面。
成功标准：刷新后仍停留在 Dropdown 页。
做完后告诉我刷新后下拉框的选中值。
```

### 24. 忘记密码表单

- 打开：https://the-internet.herokuapp.com/forgot_password
- 通过：提交邮箱后进入下一页，页面出现邮箱相关结果文字

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://the-internet.herokuapp.com/forgot_password
在 E-mail 框输入 test@example.com，然后点击 Retrieve password。
成功标准：离开填写页，进入提交后的结果页。
做完后告诉我最终 URL 和页面上的结果文字。
```

### 25. 待办列表

- 打开：https://demo.playwright.dev/todomvc
- 通过：列表里还有已完成的 `buy milk`，`walk dog` 已删除

```text
请用浏览器完成这个任务，不要用 web_fetch 或 web_search 代替打开页面。
打开 https://demo.playwright.dev/todomvc
新增两条待办：buy milk 和 walk dog。
把 buy milk 标记为完成，然后删除 walk dog。
成功标准：列表中还能看到 buy milk，且它是完成状态；walk dog 已经不在列表里。
做完后告诉我最终列表里还剩哪些待办。
```

## 结果

| 任务 | 结果 | 最终页面 | 失败原因 |
| --- | --- | --- | --- |
| 1 登录 | 未测 |  |  |
| 2 搜索 | 未测 |  |  |
| 3 上传 | 未测 |  |  |
| 4 弹窗 | 未测 |  |  |
| 5 读取正文 | 未测 |  |  |
| 6 看截图 | 未测 |  |  |
| 7 下拉框 | 未测 |  |  |
| 8 复选框 | 未测 |  |  |
| 9 数字输入 | 未测 |  |  |
| 10 悬停 | 未测 |  |  |
| 11 按键 | 未测 |  |  |
| 12 滚动 | 未测 |  |  |
| 13 iframe 输入 | 未测 |  |  |
| 14 Shadow DOM | 未测 |  |  |
| 15 新窗口 | 未测 |  |  |
| 16 JS Alert | 未测 |  |  |
| 17 JS Confirm | 未测 |  |  |
| 18 动态加载 | 未测 |  |  |
| 19 动态控件 | 未测 |  |  |
| 20 增删元素 | 未测 |  |  |
| 21 Cookie 横幅 | 未测 |  |  |
| 22 跳转后返回 | 未测 |  |  |
| 23 刷新页面 | 未测 |  |  |
| 24 忘记密码表单 | 未测 |  |  |
| 25 待办列表 | 未测 |  |  |

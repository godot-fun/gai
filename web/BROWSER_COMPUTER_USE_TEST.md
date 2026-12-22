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

## 结果

| 任务 | 结果 | 最终页面 | 失败原因 |
| --- | --- | --- | --- |
| 1 登录 | 未测 |  |  |
| 2 搜索 | 未测 |  |  |
| 3 上传 | 未测 |  |  |
| 4 弹窗 | 未测 |  |  |

# Video Generate CLI

从项目根目录运行，使用 .dependency/manifest.json 中的默认 Python 和 FFmpeg。需要带 libass、libx264 和 AAC 的 FFmpeg、同目录 ffprobe 以及支持中文的字体。本项目 Windows 环境使用 Microsoft YaHei 和 Segoe UI Black。自动模式会试用 NVENC，失败后回退到 CPU。

## 测试

```powershell
.dependency/python/python.exe .agents/skills/video-generate/scripts/test_generate.py
```

## 用本地媒体库生成

以下示例用于复现本次项目的输入方式。更换音源时同时换用对应字幕和新标题。版本号取自本次要求或实际核对的发布页。

```powershell
.dependency/python/python.exe .agents/skills/video-generate/scripts/generate.py --audio songs/pick/1.wav --srt songs/pick/1.srt --title "直到目标结束" --version v0.3.0 --plan
.dependency/python/python.exe .agents/skills/video-generate/scripts/generate.py --audio songs/pick/1.wav --srt songs/pick/1.srt --project GAI --version v0.3.0 --url https://github.com/godot-fun/gai --title "直到目标结束"
.dependency/python/python.exe .agents/skills/video-generate/scripts/generate.py --audio songs/pick/1.wav --srt songs/pick/1.srt --title "直到目标结束" --version v0.3.0 --covers-only --ratios 16:9 9:16 -o songs/pick/video-generate/alternate-covers
```

- `--plan` 输出 JSON 计划，不生成视频。完整生成默认写入音源旁的 `video-generate/<音源名>/`。用 `-o` 指定新的目录，已有目录不会覆盖。
- 所有模式均须显式传入音乐文件 `--audio` 和 UTF-8 字幕文件 `--srt`，即使文件同名也不能省略。字幕保留多行文本，拒绝倒序、重叠、超出音频范围和不足一帧的字幕。字幕为纯文本，采用最近的 60 fps 帧边界。原文件另存为 lyrics.srt。
- `--project` 默认 GAI，`--url` 默认项目主页，`--title` 默认音源文件名，`--version` 默认留空。切换项目时同时指定对应 URL 和素材。二维码只适用于本地 GAI 项目地址，使用库中现有的 03_Brand/GAI-GitHub-QR.png。
- `--library` 默认 songs/GAI-4K-Assets。自动模式按字幕时间分段，依次取 01_Visuals 下的 MP4、MOV、MKV 或 WebM，短片自动循环。优先用 03_Brand 下的无版号片头和波纹片尾。可改用 `--clips` 指定独立视频目录，或用 `--shots` 定义精确切点。自定义镜头应包含片头片尾背景。所有原片音轨均忽略。
- `--encoder auto|cpu|gpu` 设置视频编码。默认输出 release.mp4、clean.mp4、lyrics.srt、film.ass、timeline.json 和 covers。clean.mp4 无声且不添加文字，但保留原片已有的内容。只给定旧版带字幕成片时，请先确认可用的干净原片。
- `--cover-align left right left` 依次设置 Whale、Aurora、PixelCity 三款横版的文字对齐方向（示例即默认值）。左对齐从 x=720 向右排，右对齐从 x=3120 向左排。自定义镜头按取帧顺序指定三个方向。务必按 SKILL.md 逐张检查裁切效果。
- `--ratios` 仅支持 `16:9` 和 `9:16`。可单选，默认三款各两种，共 6 张高质量 JPG 和对应 ASS 排版。文件名为 `横版-主题-16x9.jpg` 或 `竖版-主题-9x16.jpg`，排版文件仅将扩展名换为 `.ass`。横版为 3840×2160，按画面留白排版。平台居中裁切为 4:3 时会去掉左右各 480 像素，所有关键信息须保留在中央 2880×2160 范围内。竖版为 2160×3840。优先取竖屏专用背景，缺失时按比例填充裁切。自定义素材用前三个镜头取帧，不足时循环。`--covers-only` 仅做封面，仍校验音乐和 SRT。`--no-covers` 跳过封面。

## 镜头表

可直接读取上次导出的 timeline.json，或提供 UTF-8 JSON 数组。start 是相对于新音源起点的秒数。第一项从 0 开始，后续严格递增，最后一段延续到音乐结束。file 相对镜头表或为绝对路径。下面示例保存到 songs/GAI-4K-Assets/shots.json 后使用。请按新歌重排，避免把这里的时间当作通用模板。

```json
[
  {"start": 0, "file": "03_Brand/03_Gear_Clear.mp4"},
  {"start": 3.24, "file": "02_Features/01_Desktop.mp4"},
  {"start": 7.81, "file": "02_Features/02_Browser.mp4"},
  {"start": 15.25, "file": "01_Visuals/01_Aurora_Fjord.mp4"}
]
```

```powershell
.dependency/python/python.exe .agents/skills/video-generate/scripts/generate.py --audio songs/pick/1.wav --srt songs/pick/1.srt --title "直到目标结束" --version v0.3.0 --shots songs/GAI-4K-Assets/shots.json -o songs/pick/video-generate/custom
```

脚本负责按镜头表硬切、叠字、封面和时长校验。若要原宣传片的特定着色器转场、音频波形或重新绘制功能界面，可参考本地素材库 04_Source 中的源工程，先检查其对原歌曲和版本的绑定，再在独立工作目录改编。

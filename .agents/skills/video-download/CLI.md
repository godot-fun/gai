# Video download CLI

Run from the repository root with GAI Web running. The script reads HOST and PORT from `web/.env`, falling back to `web/.env.example`. Replace the sample BV identifier with a supported link.

## Save to the default directory

```powershell
.dependency/python/python.exe .agents/skills/video-download/scripts/download.py --url "https://www.bilibili.com/video/BV1234567890"
```

## Choose a directory or filename

```powershell
.dependency/python/python.exe .agents/skills/video-download/scripts/download.py --url "https://www.bilibili.com/video/BV1234567890?p=2" -o "D:/videos/"
.dependency/python/python.exe .agents/skills/video-download/scripts/download.py --url "https://www.bilibili.com/video/BV1234567890?p=2" -o "D:/videos/part-2.mp4"
```

The script posts `url` and a private `outputDir` to `/video/download`. It polls `/video/download/status` every two seconds for up to two hours. Progress and the task ID go to stderr. A timeout stops polling without cancelling the server task. The destination filesystem must support hard links.

## Offline unit tests

```powershell
.dependency/python/python.exe .agents/skills/video-download/scripts/test_download.py
```

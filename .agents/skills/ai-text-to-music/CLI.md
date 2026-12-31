# ai-text-to-music

Uses default `python` (`.dependency/python/`) and the `yue2-studio` engine entry. Run from repo root; outputs default to `<lyrics-file-dir>/ai-text-to-music/` when `--lyrics` is a `.txt` / `.md` file, else `<current-dir>/ai-text-to-music/`. A literal `\n` inside `--lyrics` becomes a newline. Every song of a run lands in that one directory as `trackNN_<genre>.mp3`.

unit tests:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/test_run_song.py
```

Check the install (engine, DLLs, weights, server state):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py doctor
```

Generate one song with the defaults (`cot=full`, a random engine-drawn seed, `steps=32`, MP3 at 320 kbps) into `tmp/song/`:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, warm piano pop, expressive female voice, acoustic piano, rounded bass and light drums, 88 BPM" --lyrics "[Verse]\nNeon fades along the lane\nFootsteps keep the time of rain\nFold the night and leave it here\nMorning has a sky to clear\n\n[Chorus]\nLet the day come into view\nEvery road begins with you\nHold a little room for light\nWe will sing beyond the night" -o tmp/song
```

Two acoustic variations of the same song (same score, `seed` and `seed+1`):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "Mandarin, city pop, upbeat, groovy bass, bright female vocal, 112 BPM" --lyrics "[Verse]\n夜色落在空荡的街\n每个承诺都旧了一些\n\n[Chorus]\n于是我穿过夜色去找你\n哪怕地图说该掉头" -o tmp/variations --variations 2
```

Ten different songs from the same style + lyrics (`--count 10`: each gets its own random seed, all land in `tmp/songs/` as `track00_synthwave-electropop.mp3` … `track09_synthwave-electropop.mp3`):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "Mandarin, synthwave electropop, confident female vocal, 122 BPM" --lyrics "[Verse]\n夜色落在空荡的街\n每个承诺都旧了一些\n\n[Chorus]\n于是我穿过夜色去找你\n哪怕地图说该掉头" -o tmp/songs --count 10
```

Lyrics from a file — `--lyrics <path>`, all songs land beside it in `<lyrics-file-dir>/ai-text-to-music/`:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "Mandarin, city pop, bright female vocal, 112 BPM" --lyrics songs/anthem/歌词.md --count 5
```

Reproduce specific songs with an explicit base seed (`--seed N`: song i uses `N + i`; the resolved seeds are printed):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics "[Verse]\nhello\n\n[Chorus]\nworld" -o tmp/takes --count 3 --seed 9001
```

Stop the engine started by this skill:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py stop
```

## Native audio options

The default MP3 uses about 2.4 MB per minute. A ten-minute track uses about 24 MB, excluding sidecar files. There is no hard size cap.
Choose a lower bitrate for smaller files or WAV for editing. Omit `--mp3-bitrate` for WAV.

```powershell
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics "[Verse]\nAmber lights along the quay" --mp3-bitrate 192 -o tmp/song-192
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics "[Verse]\nAmber lights along the quay" --output-format wav24 -o tmp/song-wav
```

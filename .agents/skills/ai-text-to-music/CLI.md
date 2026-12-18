# ai-text-to-music

Uses default `python` (`.dependency/python/`) and the `yue2-studio` engine entry. Run from repo root; outputs default to `<current-dir>/ai-text-to-music/`. A literal `\n` inside `--lyrics` becomes a newline.

unit tests:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/test_run_song.py
```

Check the install (engine, DLLs, weights, server state):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py doctor
```

Generate one song with the defaults (`cot=full`, `seed=831001`, `steps=32`, `wav24`) into `tmp/song/`:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, warm piano pop, expressive female voice, acoustic piano, rounded bass and light drums, 88 BPM" --lyrics "[Verse]\nNeon fades along the lane\nFootsteps keep the time of rain\nFold the night and leave it here\nMorning has a sky to clear\n\n[Chorus]\nLet the day come into view\nEvery road begins with you\nHold a little room for light\nWe will sing beyond the night" -o tmp/song
```

Two acoustic variations of the same song (same score, `seed` and `seed+1`):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "Mandarin, city pop, upbeat, groovy bass, bright female vocal, 112 BPM" --lyrics "[Verse]\n夜色落在空荡的街\n每个承诺都旧了一些\n\n[Chorus]\n于是我穿过夜色去找你\n哪怕地图说该掉头" -o tmp/variations --variations 2
```

Ten different songs from the same style + lyrics (`--count 10`: song i uses `seed + i`, each in its own `songNN/` subdirectory):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "Mandarin, synthwave electropop, confident female vocal, 122 BPM" --lyrics "[Verse]\n夜色落在空荡的街\n每个承诺都旧了一些\n\n[Chorus]\n于是我穿过夜色去找你\n哪怕地图说该掉头" -o tmp/songs --count 10
```

Different songs from an explicit base seed / a random base seed (`--seed -1` prints the drawn seed):

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics "[Verse]\nhello\n\n[Chorus]\nworld" -o tmp/takes --count 3 --seed 9001
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics "[Verse]\nhello\n\n[Chorus]\nworld" -o tmp/takes2 --count 3 --seed -1
```

Stop the engine started by this skill:

```bash
.dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py stop
```

# Godot warning scan

Run from the repository root with the default Python 3.14 and Godot 4.8 editor in `.dependency/manifest.json`. The wrapper uses the editor directly with `--headless --debug`. It loads scripts without opening the main scene. Use a trusted, imported project with an up-to-date Godot class cache.

## Manual commands

```powershell
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --output .godot/warnings-before.json
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py zfoo/utils/OSUtils.gd agent/views/visuals/jarvis --output .godot/warnings.csv
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --check --output .godot/warnings-after.json --log-file .godot/warnings-after.log
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --project path/to/project --check
```

Paths are relative to the project root. Omit them for the whole project. Discovery skips hidden folders, `.gdignore` trees and nested projects. Autoloads and dependencies can load even in a scoped scan. Only requested files contribute to the warning total. Errors from any script invalidate the run.

The scanner prints `GDScript::reload` warnings and a summary. Optional JSON reports include the loaded count and warnings. CSV reports contain `file,line,code,message`. Use a separate output path for each run. Only trust reports from completed scans. Use `--log-file` to retain the full Godot output, including startup and shutdown messages outside the warning count.

Exit 0 means the scan completed. With `--check`, exit 1 means warnings remain. Exit 2 means an input, engine, timeout or coverage failure. Correct the failure before comparing counts.

## Unit tests

```powershell
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/test_scan.py
```

After source changes run the matching project scenes, for example the framework utility tests.

```powershell
.dependency/python/python.exe -c "import json, subprocess, sys; sys.exit(subprocess.call([json.load(open('.dependency/manifest.json'))['godot']['bin'], '--headless', '--path', '.', 'res://test/utils/UtilsTest.tscn']))"
```

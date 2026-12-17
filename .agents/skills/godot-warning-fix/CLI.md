# Godot warning scan

Run these examples from the repository that hosts the skill. The scanner locates the Godot 4.8 editor in that repository's `.dependency/manifest.json` relative to the installed script. Use its default Python 3.14. The target can be any trusted, compatible, imported Godot project with an up-to-date class cache. It needs no dependency manifest or special autoload.

## Manual commands

```powershell
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --output .godot/warnings-before.json
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py zfoo/utils/OSUtils.gd agent/views/visuals/jarvis --output .godot/warnings.csv
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --check --output .godot/warnings-after.json --log-file .godot/warnings-after.log
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --project "D:/Godot Projects/My Game" --check --output .godot/game-warnings.json
```

`--project` selects the folder containing `project.godot` and defaults to the working directory. Script and directory filters are relative to the target project. Report and log paths are relative to the working directory. Omit the filters for the whole project. Discovery skips hidden folders, `.gdignore` trees and nested projects.

The scanner runs `--headless --debug` without opening the main scene. Autoloads and dependencies can run even in a scoped scan. Only requested files contribute to the warning total. Engine errors from any script invalidate the run. Projects that disable automatic quit receive Godot's window close notification before exit.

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

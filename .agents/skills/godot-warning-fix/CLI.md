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

## Shutdown audit

Run only trusted, self-terminating scenes. Use a new output directory per run. Paths to scenes are relative to the chosen project. The output path is relative to the working directory.

```powershell
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/test_leaks.py
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/leaks.py --project "D:/Godot Projects/My Game" --output .godot/leaks-before --timeout 180 tests/WidgetTest.tscn tests/AudioTest.tscn
```

For this repository, prepare the test environment including the web configuration and GDExtension binaries. Discover the unit runner scenes with ripgrep and pass the project-specific user arguments separately. Review the list before executing it.

```powershell
$scenes = @(rg -l 'res://zfoo/gdtest/UnitTest\.gd' -g '*.tscn' | Sort-Object)
$scenes
.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/leaks.py --output .godot/leaks-before --user-arg=--log-file '--user-arg={log}' --user-arg=--data-dir '--user-arg=.godot/leaks-before/{id}' $scenes
```

Each scene runs separately with `--headless --verbose --debug --ignore-error-breaks`. The timeout defaults to 120 seconds per scene. Pass repeatable `--user-arg=VALUE` after CLI options to forward values after Godot's separator. The script substitutes the absolute engine log path for `{log}` and the indexed scene name for `{id}`. Temporary APPDATA and LOCALAPPDATA on Windows or XDG data and config folders elsewhere reduce shared state. They do not sandbox games or isolate arbitrary file writes, external programs, credentials or network calls.

Inspect `report.json` and each numbered `.txt` capture of stdout and stderr. The engine's `.log` may omit late shutdown messages. The report updates after each scene. `rid_allocations` sums numeric RID allocation messages. `listed_instances` counts verbose instance lines. Inspect the raw diagnostics for other engine formats. Compare its length and paths with the requested list and verify test execution in the captures. A null exit code indicates a timeout with incomplete shutdown evidence. Exit 0 means no detected failures or leaks, 1 flags diagnostics or process failure, and argument errors exit 2. A clean process alone cannot prove that tests ran.

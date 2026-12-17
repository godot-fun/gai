---
name: godot-warning-fix
description: Find and fix GDScript warnings in Godot projects. Use when asked to audit or repair Godot debugger warnings such as GDScript::reload, shadowed names or redundant await without opening the main scene.
---

Run the commands below from the skill host's repository root with its manifest Python and Godot editor. To scan another project, include `--project path/to/project` on every scan and run that project's own tests. The target needs no copy of this skill or its toolchain. See [CLI.md](CLI.md) for scope, reports and exit codes. Only scan trusted projects. Loading scripts runs autoloads and static initializers.

1. Capture a baseline with `.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --output .godot/warnings-before.json`. Check the loaded count and resolve any scan errors before editing. For a scan-only request, report the findings and stop.
2. For repairs, read each affected scope and its callers. Rename only the conflicting binding and its references, including external uses of renamed members. Preserve dictionary keys, shader uniforms and serialized names. Check actual return types, enum sources and test intent before changing control flow or assertions. Keep warning settings and coverage intact. Avoid blanket replacements and warning suppressions.
3. Rescan with the same scope after each batch. For a full cleanup run `.dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --check --output .godot/warnings-after.json --log-file .godot/warnings-after.log`. Compare diagnostics and coverage with the baseline. Investigate new warnings even if the count decreased.
4. Run the relevant Godot unit test scenes per repository instructions. Check exit codes, parse errors and failure logs. Report the before/after counts, remaining diagnostics and test results. Exercise affected scenes separately for warnings that only occur during interaction.

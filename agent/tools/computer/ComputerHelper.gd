class_name ComputerHelper
extends Object


## Pass only base64 data to PowerShell so application names never become script syntax.
static func async_app(step: ComputerAction, cancel_scope: CancelScope) -> AgentToolResult:
	var launch := step is ComputerAction.OpenApp
	var query: String = step.app if launch else step.query
	var script := StringUtils.format("""$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$q = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('{}'))
$apps = @(Get-StartApps | Where-Object { $_.Name.IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
""", Marshalls.utf8_to_base64(query.strip_edges()))
	if launch:
		script += """$exact = @($apps | Where-Object { $_.Name -eq $q })
if ($exact.Count) { $apps = $exact }
if (!$apps.Count) { 'Application not found. Use list_apps.'; exit 1 }
if ($apps.Count -gt 1) { 'Multiple applications matched:'; $apps.Name; exit 1 }
Start-Process ('shell:AppsFolder\\' + $apps[0].AppID)
'Launch requested: ' + $apps[0].Name"""
	else:
		script += "if ($apps.Count) { $apps.Name | Sort-Object } else { 'No applications found' }"
	var result := await OSUtils.async_execute(["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", script], false, 10000, cancel_scope)
	var output := result.output.build_string().strip_edges()
	return AgentToolResult.ok(output) if result.exit_code == 0 else AgentToolResult.error(output)


static func async_input(step: ComputerAction, mapping: ComputerScreenshot, cancel_scope: CancelScope) -> String:
	if step is ComputerAction.TypeText:
		const CHUNK_SIZE := 64
		var text: String = step.text
		for offset in range(0, text.length(), CHUNK_SIZE):
			if offset > 0:
				await ThreadUtils.async_sleep(8)
			if cancel_scope.cancelled:
				return "Cancelled, text may be partially entered"
			var error: String = NativeOS.type_text(text.substr(offset, CHUNK_SIZE), offset == 0, offset + CHUNK_SIZE >= text.length())
			if not error.is_empty():
				return StringUtils.format("{} (text may be partially entered)", error)
	elif step is ComputerAction.Keypress:
		return NativeOS.keypress(ComputerAction.key_codes(step.keys))
	elif step is ComputerAction.MouseAction:
		var point := mapping.image_to_screen(step.point())
		if step is ComputerAction.Move:
			return NativeOS.mouse_move(point)
		if step is ComputerAction.DoubleClick:
			return NativeOS.mouse_double_click(point)
		if step is ComputerAction.Click:
			return NativeOS.mouse_click(point, step.mouse, ComputerAction.key_codes(step.keys))
		if step is ComputerAction.Scroll:
			return NativeOS.mouse_scroll(point, step.scroll_x, step.scroll_y, ComputerAction.key_codes(step.keys))
		if step is ComputerAction.Drag:
			var keys := ComputerAction.key_codes(step.keys)
			var start := Vector2(point)
			var target := Vector2(mapping.image_to_screen(step.target_point()))
			var count := clampi(ceili(start.distance_to(target) / 10.0), 1, 16)
			for i in range(count + 1):
				if i > 0:
					await ThreadUtils.async_sleep(12)
				if cancel_scope.cancelled:
					return "Drag cancelled"
				var position := Vector2i(start.lerp(target, float(i) / count).round())
				var error: String = NativeOS.mouse_drag(position, keys, i == 0, i == count)
				if not error.is_empty():
					return error
	return ""

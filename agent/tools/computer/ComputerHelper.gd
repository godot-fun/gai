class_name ComputerHelper
extends Object


## Pass only base64 data to PowerShell so application names never become script syntax.
static func async_app(query: String, launch: bool, cancel_scope: CancelScope) -> AgentToolResult:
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
	if result.exit_code != 0 and cancel_scope.cancelled:
		return AgentToolResult.error("Cancelled")
	var output := result.output.build_string().strip_edges()
	return AgentToolResult.ok(output) if result.exit_code == 0 else AgentToolResult.error(output)


static func async_type_text(text: String, cancel_scope: CancelScope) -> String:
	const CHUNK_SIZE := 64
	for offset in range(0, text.length(), CHUNK_SIZE):
		if offset > 0:
			await ThreadUtils.async_sleep(8)
		if cancel_scope.cancelled:
			return "Cancelled, text may be partially entered"
		var error: String = NativeOS.type_text(text.substr(offset, CHUNK_SIZE), offset == 0, offset + CHUNK_SIZE >= text.length())
		if not error.is_empty():
			return StringUtils.format("{} (text may be partially entered)", error)
	return ""


static func async_drag(from: Vector2i, to: Vector2i, keys: PackedInt32Array, cancel_scope: CancelScope) -> String:
	var start := Vector2(from)
	var target := Vector2(to)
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

class_name ClipboardHelper
extends Object

## System clipboard access for the app: text copy, image pixels, and Explorer file lists.
## Godot exposes clipboard text and images, but not Explorer's CF_HDROP file list.

## Copy nonblank text verbatim, preserving leading and trailing whitespace.
static func copy_text(text: String) -> void:
	if StringUtils.is_blank(text):
		return
	DisplayServer.clipboard_set(text)
	pass


static func has_image() -> bool:
	return DisplayServer.clipboard_has_image()


static func get_image() -> Image:
	return DisplayServer.clipboard_get_image()


## Windows FileDropList paths. Explorer may publish both FileDropList and text flavors for copied
## files, so always inspect FileDropList on Windows; an empty result lets pixels and ordinary text
## continue. Other platforms return empty because Godot has no file-list clipboard API.
static func async_get_file_paths() -> PackedStringArray:
	if not OSUtils.is_windows():
		return PackedStringArray()
	# Get-Clipboard passes FileDropList as one collection object on some PowerShell versions, causing
	# a direct pipeline to join all paths into one invalid path. Expand FullName before encoding items.
	# Base64 keeps Unicode paths intact; commas are safe delimiters because Base64 never contains them.
	var script := "$paths = (Get-Clipboard -Format FileDropList -ErrorAction SilentlyContinue).FullName; " \
		+ "$encoded = foreach ($path in $paths) { " \
		+ "[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($path)) }; " \
		+ "[Console]::Out.Write(($encoded -join ','))"
	# Spawning PowerShell costs a few hundred milliseconds, so the probe runs on the thread pool
	# instead of stalling the frame the paste arrived on. The timeout keeps a hung shell from
	# swallowing the paste: it gives up and lets pixels or plain text through.
	var result: OSUtils.ExecResult = await OSUtils.async_execute(PackedStringArray([
		"powershell.exe", "-NoProfile", "-NonInteractive", "-STA", "-Command", script
	]), false, 3000)
	if result.exit_code != 0:
		return PackedStringArray()
	return decode_file_paths(result.output.build_string().strip_edges())


static func decode_file_paths(output: String) -> PackedStringArray:
	var paths := PackedStringArray()
	for encoded_path in output.split(",", false):
		paths.append(Marshalls.base64_to_utf8(encoded_path.strip_edges()))
	return paths

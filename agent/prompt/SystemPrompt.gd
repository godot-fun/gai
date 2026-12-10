class_name SystemPrompt
extends RefCounted

## Minimal coding-agent system prompt (Pi-style, under ~500 tokens).
## A workspace-root [constant SYSTEM_PATH] replaces the generated prompt entirely when present.
## [method reload_system_context] re-reads the file, so a new session picks up an edited
## SYSTEM.md without restarting the app.


# ---------------------------------------------------------------------------
# SYSTEM.md override
# ---------------------------------------------------------------------------

## Workspace-root file that overrides the generated prompt.
const SYSTEM_PATH := "SYSTEM.md"

static var system_context: String = ""


static func _static_init() -> void:
	reload_system_context()
	pass


static func reload_system_context() -> String:
	system_context = ""
	var path := Workspace.resolve_workspace_path(SYSTEM_PATH)
	if FileAccess.file_exists(path):
		system_context = FileUtils.read_file_to_string(path)
	return system_context


static func get_system_context() -> String:
	return system_context

static func has_system_context() -> bool:
	return StringUtils.is_not_blank(system_context)



# ---------------------------------------------------------------------------
# Prompt selection
# ---------------------------------------------------------------------------

static func build_context() -> String:
	if has_system_context():
		return get_system_context()
	return build_generated_prompt()



# ---------------------------------------------------------------------------
# Generated prompt
# ---------------------------------------------------------------------------

## Sections are joined with one blank line and skipped when empty, so a missing block never leaves a hole.
static func build_generated_prompt() -> String:
	var build := StringBuilder.new()
	build.append("You are a coding agent in a Godot project workspace.")
	build.append(StringUtils.format("Workspace: {}", Workspace.get_workspace_dir()))
	build.append_if_not_empty(build_runtime_context())
	build.append_if_not_empty(build_os_context())
	return build.build_joined("\n\n")


## Runtimes the prompt always lists, godot first because it heads the whole workspace rather than backing one
## skill. Every one of them is resolved the same way — manifest `bin` plus a probed `--version` — so the list
## needs no special case. Skill-specific runtimes are resolved by their skills, so they stay out.
const CORE_RUNTIMES: Array[String] = ["godot", "python", "node"]


## One row per runtime: the absolute executable, annotated with its version in brackets.
##
## Absolute on purpose: the toolchain lives in the app dir while commands run inside the workspace, so a
## repo-relative path would point at the wrong tree — usually at a workspace that has no `.dependency/` at
## all. The version carries the more useful half of the fact: it decides which language features the agent
## may use, and a wrong guess shows up as a parse error in the written script, not as a missing file.
##
## The version is a bracketed annotation rather than a word of the name: `python (3.14)` cannot be mistaken
## for the executable `python3.14` that usually is not on PATH, and the path stays the last bare token of
## the row, so anything copied out of it is runnable as-is. The header says the runtimes are off PATH
## because that is the mistake the paths alone invite.
##
## Not a Markdown link like the skill and memory rows: those point at documents the agent opens, so
## `[name](<path>)` matches the click and the read tool. This row is an argv — the run tool needs the bare
## path, link brackets would only have to be stripped again, and a click in the UI would launch the binary.
static func build_runtime_context() -> String:
	var rows := StringBuilder.new()
	for runtime: String in CORE_RUNTIMES:
		var bin := DependencyManifest.get_runtime_bin(runtime)
		if StringUtils.is_blank(bin):
			continue
		var version := DependencyManifest.get_runtime_version(runtime)
		var label := runtime if version.is_empty() else StringUtils.format("{} ({})", runtime, version)
		rows.append(StringUtils.format("- {}: {}", label, bin))
	if rows.is_empty():
		return StringUtils.EMPTY
	var build := StringBuilder.new()
	build.append("Runtimes (absolute paths, not on PATH):")
	build.append(rows.build_joined(FileUtils.NEWLINE_LF))
	return build.build_joined(FileUtils.NEWLINE_LF)


static func build_os_context() -> String:
	var build := StringBuilder.new()
	build.append(build_operating_system_context())
	build.append(build_cpu_context())
	build.append(build_memory_context())
	build.append(build_gpu_context())
	build.append(build_locale_context())
	build.append(build_shell_context())
	return build.build_joined(FileUtils.NEWLINE_LF)


## Builds one concise line with the operating system. The distribution is only added when it says
## something beyond the OS name — Windows reports "Windows" as its distribution, which is noise.
static func build_operating_system_context() -> String:
	var os_name := OS.get_name()
	var os_version := OS.get_version()
	var distro := OS.get_distribution_name()
	var has_distro := StringUtils.is_not_blank(distro) and distro.to_lower() != os_name.to_lower()
	if has_distro:
		return StringUtils.format("OS: {} {}, distribution: {}", os_name, os_version, distro)
	return StringUtils.format("OS: {} {}", os_name, os_version)


## Builds one concise line containing the system locale and the UTC offset. The raw zone name is
## skipped because the OS returns it in the system language ("中国标准时间"), which mixes scripts
## inside an otherwise English prompt and is harder for the model to reason about than an offset.
static func build_locale_context() -> String:
	return StringUtils.format("Locale: {} · {}", OS.get_locale(), build_utc_offset_context())


## Formats the system UTC offset as UTC+08:00. Godot reports the offset in whole minutes east of UTC.
static func build_utc_offset_context() -> String:
	var offset := int(Time.get_time_zone_from_system().get("bias", 0))
	var absolute := absi(offset)
	return "UTC%s%02d:%02d" % ["+" if offset >= 0 else "-", absolute / 60, absolute % 60]


## Builds one line naming the shell used by command-line tools.
static func build_shell_context() -> String:
	if OSUtils.is_windows():
		return "Shell: Git Bash"
	return "Shell: /bin/bash"


## Builds one concise line containing CPU core count and architecture.
static func build_cpu_context() -> String:
	var arch := ""
	if OS.has_feature("arm64"):
		arch = "arm64"
	elif OS.has_feature("x86_64") or OS.has_feature("x64"):
		arch = "x86_64"
	elif OS.has_feature("x86_32") or OS.has_feature("x86"):
		arch = "x86"
	elif OS.has_feature("arm32"):
		arch = "arm32"
	if StringUtils.is_not_blank(arch):
		return StringUtils.format("CPU: {} cores, architecture: {}", OS.get_processor_count(), arch)
	return StringUtils.format("CPU: {} cores", OS.get_processor_count())


## Builds one line containing total physical memory reported by the operating system.
static func build_memory_context() -> String:
	var memory_info := OS.get_memory_info()
	var physical := int(memory_info.get("physical", 0))
	if physical > 0:
		return StringUtils.format("Memory: {}", String.humanize_size(physical))
	return "Memory: unknown"


## Builds one line containing the active GPU name and total VRAM on supported desktop platforms.
static func build_gpu_context() -> String:
	var gpu_name := RenderingServer.get_video_adapter_name()
	if StringUtils.is_blank(gpu_name):
		return "GPU: unknown"
	var video_memory_total := 0
	if OSUtils.is_windows():
		# The registry exposes the full 64-bit VRAM size; Win32_VideoController may truncate it to 4 GiB.
		var command := r"$values = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Video\*\0000' -Name 'HardwareInformation.qwMemorySize' -ErrorAction SilentlyContinue | ForEach-Object { $_.'HardwareInformation.qwMemorySize' }; ($values | Measure-Object -Maximum).Maximum"
		var result := OSUtils.execute(PackedStringArray(["powershell.exe", "-NoProfile", "-Command", command]), false)
		if result.exit_code == 0:
			video_memory_total = int(result.output.build_string().strip_edges())
	elif OS.get_name() == "Linux":
		# Dedicated GPUs expose their total VRAM through DRM sysfs.
		var result := OSUtils.execute(PackedStringArray(["/bin/sh", "-c", "cat /sys/class/drm/card*/device/mem_info_vram_total 2>/dev/null | sort -nr | head -n 1"]), false)
		if result.exit_code == 0:
			video_memory_total = int(result.output.build_string().strip_edges())
	if video_memory_total > 0:
		return StringUtils.format("GPU: {}, VRAM: {}", gpu_name, String.humanize_size(video_memory_total))
	return StringUtils.format("GPU: {}", gpu_name)

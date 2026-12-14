# Run the visual effect preview scene (res://agent/test/visual/VisualEffectPreview.tscn) directly.
# Usage, from anywhere (the project root is derived from this file):
#   ./agent/test/shell/visual-effect-preview.ps1  |  ./agent/test/shell/visual-effect-preview.ps1 --data-dir .gai3
# Same launch shape as agent.ps1: refresh the import cache, then start Godot on the scene.
# Extra arguments are forwarded to Godot as user args (after `--`).

param(
	# Extra arguments are forwarded to Godot as user args (after `--`), e.g. --data-dir <path>.
	[Parameter(ValueFromRemainingArguments = $true)]
	[string[]]$Rest
)

$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------------------
# Normalize the inherited environment
# ---------------------------------------------------------------------------
# Windows env names are case-insensitive, but Start-Process throws on a process environment holding
# two names that differ only in case. Git Bash exports both NO_PROXY and no_proxy, so launching this
# script from a bash session would fail before Godot ever starts. Drop the lowercase duplicate and
# keep the uppercase spelling (ProxyUtils reads HTTPS_PROXY / HTTP_PROXY / ALL_PROXY first anyway).

foreach ($Key in @([System.Environment]::GetEnvironmentVariables().Keys)) {
	$Upper = $Key.ToUpperInvariant()
	if ($Key -cne $Upper -and $null -ne [System.Environment]::GetEnvironmentVariable($Upper, "Process")) {
		[System.Environment]::SetEnvironmentVariable($Key, $null, "Process")
	}
}

# ---------------------------------------------------------------------------
# Console step output
# ---------------------------------------------------------------------------
# Two visible steps: refresh import cache -> start the preview scene.
# Each step prints "[n/2] title" up front and "[n/2] done in 4.1s" when it ends.
# Plain ASCII only: this launcher runs on Windows PowerShell 5.1, which has no $PSStyle.

$StepTotal = 2
$StepIndex = 0

function Write-Step([string]$Title) {
	$script:StepIndex++
	$script:StepStarted = Get-Date
	Write-Host ""
	Write-Host ("[{0}/{1}] {2}" -f $script:StepIndex, $script:StepTotal, $Title) -ForegroundColor Cyan
}

function Write-StepDone([string]$Status = "done", [string]$Detail = "") {
	$Seconds = ((Get-Date) - $script:StepStarted).TotalSeconds
	$Suffix = ""
	if ($Detail -ne "") {
		$Suffix = " ({0})" -f $Detail
	}
	$Color = switch ($Status) {
		"done" { "Green" }
		"started" { "Green" }
		"skipped" { "Yellow" }
		default { "Red" }
	}
	Write-Host ("[{0}/{1}] {2} in {3:0.0}s{4}" -f $script:StepIndex, $script:StepTotal, $Status, $Seconds, $Suffix) -ForegroundColor $Color
}

# ---------------------------------------------------------------------------
# Preview scene and shared user data
# ---------------------------------------------------------------------------
# The preview reads the same settings the app does (theme, locale, last visual type), so it must
# resolve the same user:// folder. Godot has no CLI flag for user://, so point APPDATA at the repo
# like agent.ps1 does; a preview then keeps its settings instead of scattering them over %APPDATA%.

# This script lives in <root>/agent/test/shell, so the project root is three folders up. Resolving it
# keeps the script runnable from any working directory.
$Root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..\..\..")).Path
$Scene = "res://agent/test/visual/VisualEffectPreview.tscn"
$DataDir = ".gai"
$env:APPDATA = Join-Path $Root $DataDir

# ---------------------------------------------------------------------------
# Resolve Godot editor from dependency manifest
# ---------------------------------------------------------------------------
# Binary path: .dependency/manifest.json -> godot.bin (setup: Dependency.md).

$ManifestPath = Join-Path $Root ".dependency\manifest.json"

if (-not (Test-Path -LiteralPath $ManifestPath)) {
	Write-Host "Missing .dependency/manifest.json. See Dependency.md" -ForegroundColor Red
	exit 1
}

$Manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
$GodotEntry = $Manifest.godot
if ($null -eq $GodotEntry -or -not $GodotEntry.populated) {
	Write-Host "godot is not populated in .dependency/manifest.json. See Dependency.md" -ForegroundColor Red
	exit 1
}

$Editor = Join-Path $Root ($GodotEntry.bin -replace "/", "\")
if (-not (Test-Path -LiteralPath $Editor)) {
	Write-Host "Godot editor not found: $Editor" -ForegroundColor Red
	exit 1
}

# ---------------------------------------------------------------------------
# Refresh import cache
# ---------------------------------------------------------------------------
# Game mode never scans res://, so it only sees what .godot already contains: a new visual script or
# a changed shader would not load. Always run `--import` first — it starts the editor headless,
# syncs imports (plus global_script_class_cache.cfg and uid_cache.bin), then quits.
#
# Godot ships a GUI-subsystem exe, so `& $Editor ...` returns at once and leaves $LASTEXITCODE
# empty. Start-Process -Wait blocks until the import process really exits.

Write-Step "Refresh import cache (godot --headless --import)"

$ImportProcess = Start-Process -FilePath $Editor -ArgumentList @("--headless", "--path", $Root, "--import") -WorkingDirectory $Root -NoNewWindow -Wait -PassThru
$ImportExit = $ImportProcess.ExitCode

if ($ImportExit -gt 0) {
	Write-StepDone "failed" "exit $ImportExit"
	exit $ImportExit
}

Write-StepDone "done" "exit 0"

# ---------------------------------------------------------------------------
# Start the preview scene
# ---------------------------------------------------------------------------
# The engine consumes its own --log-file and its value, so the same path is repeated after `--` for
# LoggerHelper. The preview gets its own log file: sharing gai.log would rotate the running app's log.
# Everything after `--` reaches the app through OS.get_cmdline_user_args().

$LogFile = "user://logs/visual_preview.log"

$UserArgs = @($Rest | Where-Object { $null -ne $_ })
# OSUtils.get_cmdline_arg_value takes the first match, so appending the default keeps a
# --data-dir passed on the command line in charge.
$UserArgs = @("--log-file", $LogFile) + $UserArgs + @("--data-dir", $DataDir)

$ArgumentList = @("--path", $Root, "--log-file", $LogFile, $Scene, "--") + $UserArgs

Write-Step ("Start preview ({0} {1})" -f $Scene, ($UserArgs -join " "))

# Stay in the foreground: a preview is a short-lived dev run, so its console output and exit code
# are more useful here than a fire-and-forget window. Close the preview window to finish the script.
try {
	$PreviewProcess = Start-Process -FilePath $Editor -ArgumentList $ArgumentList -WorkingDirectory $Root -NoNewWindow -Wait -PassThru
} catch {
	Write-StepDone "failed" $_.Exception.Message
	exit 1
}

if ($PreviewProcess.ExitCode -ne 0) {
	Write-StepDone "failed" "exit $($PreviewProcess.ExitCode)"
	exit $PreviewProcess.ExitCode
}

Write-StepDone "done" "closed"
exit 0

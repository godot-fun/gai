# Run from PowerShell with .\export_exe.ps1
param([string]$Godot)

$ErrorActionPreference = "Stop"
if (!$Godot) {
    $manifest = Join-Path $PSScriptRoot ".dependency\manifest.json"
    if (Test-Path -LiteralPath $manifest) {
        $bin = (Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json).godot.bin
        if ($bin) { $Godot = Join-Path $PSScriptRoot $bin }
    }
    if (!$Godot) { $Godot = "godot" }
}

$editor = (Get-Command $Godot -CommandType Application | Select-Object -First 1).Source
$console = $editor -replace '(?i)\.exe$', '_console.exe'
if (Test-Path -LiteralPath $console) { $editor = $console }

$dll = "gai_cpp.windows.template_release.x86_64.dll"
if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot "cpp\bin\windows\$dll"))) {
    throw "Missing $dll. Build target=template_release as described in cpp/README.md."
}

$output = Join-Path $PSScriptRoot "gai.exe"
# Godot copies the extension beside the executable. Publish only the executable.
$stage = Join-Path $PSScriptRoot (".godot\export-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $stage | Out-Null
$game = Join-Path $stage "gai.exe"
try {
    & $editor --headless --path $PSScriptRoot --export-release "Windows Desktop" $game | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Godot export failed (exit $LASTEXITCODE)." }
    if ((Get-Item -LiteralPath $game).Length -eq 0) { throw "Empty Godot export." }
    Move-Item -LiteralPath $game -Destination $output -Force
    Write-Host "Exported $output" -ForegroundColor Green
} finally {
    foreach ($file in @($game, (Join-Path $stage $dll))) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    [IO.Directory]::Delete($stage)
}

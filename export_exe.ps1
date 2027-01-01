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

$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'cpp/gai_cpp.gdextension') -Raw
# Both sections contain DLL paths. Only the Release entry belongs in this
# package, followed by the shared Windows dependencies.
$libraries, $dependencies = $manifest -split '(?m)^\[dependencies\]', 2
if ($libraries -notmatch '(?m)^\s*windows\.x86_64\.single\.release\s*=\s*"res://(cpp/bin/windows/[^"/]+\.dll)"') {
    throw "Missing Windows x86_64 release DLL in cpp/gai_cpp.gdextension."
}
$runtime = @($Matches[1].Replace('/', '\'))
foreach ($match in [regex]::Matches($dependencies, '(?m)^\s*"res://(cpp/bin/windows/[^"/]+\.dll)"\s*:')) {
    $runtime += $match.Groups[1].Value.Replace('/', '\')
}
foreach ($path in $runtime) {
    if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot $path) -PathType Leaf)) {
        throw "Missing $path. Build target=template_release as described in cpp/README.md."
    }
}

$output = Join-Path $PSScriptRoot "gai.exe"
# Godot copies the extension beside the executable. Publish only the executable.
# Isolate Godot's adjacent DLL copies from the working tree. The archive
# uses the originals at the project-relative paths returned below.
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
    foreach ($path in @('gai.exe') + $runtime) {
        $file = Join-Path $stage (Split-Path -Leaf $path)
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    [IO.Directory]::Delete($stage)
}

# Keep diagnostic output off the success stream. export.ps1 consumes these paths.
return $runtime

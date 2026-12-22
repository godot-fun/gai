# Run the real overlay in a standalone window, or use -Test for the unit scene.
[CmdletBinding()]
param([switch]$Test)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../../..')).ProviderPath
$Godot = Get-ChildItem -Path (Join-Path $Root '.dependency/godot/Godot*win64_console.exe') -File -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
if (-not $Godot) {
    $Godot = (Get-Command godot -CommandType Application -ErrorAction Stop).Source
}
$Options = @('--path', '.')
if ($Test) {
    $Options += @('--headless', 'res://agent/test/visual/liquid_frequency/LiquidFrequencyTest.tscn')
} else {
    $Options += @('--resolution', '1280x720', 'res://agent/test/visual/liquid_frequency/LiquidFrequencyPreview.tscn')
}
$Options += @('--', '--data-dir', '.godot/mercury-preview/data')

$Config = Join-Path $Root 'web/.env'
$Template = Join-Path $Root 'web/.env.example'
$AppData = $env:APPDATA
$Created = $false
Push-Location -LiteralPath $Root
try {
    $env:APPDATA = Join-Path $Root '.godot/mercury-preview'
    [void][IO.Directory]::CreateDirectory($env:APPDATA)

    # The shared WebServer initializer reads this file even in a preview.
    # A unique comment distinguishes our copy from another concurrent launch.
    if (-not (Test-Path -LiteralPath $Config)) {
        $Tag = [Text.Encoding]::UTF8.GetBytes("`n# Mercury preview $([guid]::NewGuid())`n")
        $Contents = [byte[]]([IO.File]::ReadAllBytes($Template) + $Tag)
        $Stream = $null
        try {
            $Stream = [IO.File]::Open($Config, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        } catch [IO.IOException] {
            if (-not (Test-Path -LiteralPath $Config -PathType Leaf)) { throw }
        }
        if ($Stream) {
            try {
                $Stream.Write($Contents, 0, $Contents.Length)
                $Created = $true
            } finally {
                $Stream.Dispose()
            }
        }
    }
    & $Godot @Options
    $Result = $LASTEXITCODE
} finally {
    $env:APPDATA = $AppData
    Pop-Location
    if ($Created -and (Test-Path -LiteralPath $Config -PathType Leaf)) {
        $Current = Get-Item -LiteralPath $Config -Force
        if (-not $Current.LinkType -and [System.Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes($Config), $Contents)) {
            Remove-Item -LiteralPath $Config
        }
    }
}
exit $Result

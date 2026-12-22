# Run the silent handscroll or the visual unit suite from any directory.
[CmdletBinding(DefaultParameterSetName = 'Preview')]
param(
    [Parameter(ParameterSetName = 'Preview')][switch]$Portrait,
    [Parameter(ParameterSetName = 'Tests')][switch]$Test
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../../..')).Path
$Godot = Get-ChildItem -Path (Join-Path $Root '.dependency/godot/Godot*win64_console.exe') -File -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
if (-not $Godot) {
    $Godot = (Get-Command godot -CommandType Application -ErrorAction Stop).Source
}

$Options = @('--path', '.', '--audio-driver', 'Dummy')
if ($Test) {
    $Options += @('--headless', 'res://agent/test/visual/unit/VisualUnitTest.tscn')
} else {
    $Size = if ($Portrait) { '540x960' } else { '1440x810' }
    $Options += @('--resolution', $Size, 'res://agent/test/visual/ink_landscape/InkLandscapePreview.tscn')
}
$Options += @('--', '--data-dir', '.godot/ink-preview/data')

$Config = Join-Path $Root 'web/.env'
$Template = Join-Path $Root 'web/.env.example'
$PreviousAppData = $env:APPDATA
$Temporary = $false
Push-Location -LiteralPath $Root
try {
    $env:APPDATA = Join-Path $Root '.godot/ink-preview'
    [void][IO.Directory]::CreateDirectory($env:APPDATA)
    # The common WebServer initializer reads this file even in an offline scene.
    # An inert tag distinguishes this copy from any subsequent local config.
    if (-not (Test-Path -LiteralPath $Config)) {
        $Tag = [Text.Encoding]::UTF8.GetBytes("`n# Ink preview $([guid]::NewGuid())`n")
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
                $Temporary = $true
            } finally {
                $Stream.Dispose()
            }
        }
    }
    & $Godot @Options
    $Result = $LASTEXITCODE
} finally {
    $env:APPDATA = $PreviousAppData
    Pop-Location
    if ($Temporary -and (Test-Path -LiteralPath $Config -PathType Leaf)) {
        $Current = Get-Item -LiteralPath $Config -Force
        if (-not $Current.LinkType -and [System.Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes($Config), $Contents)) {
            Remove-Item -LiteralPath $Config
        }
    }
}
exit $Result

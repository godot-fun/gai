# Open the standalone Godot preview from any directory.
[CmdletBinding()]
param(
    [ValidateSet('Tour', 'Inspect', 'Motion', 'Live')]
    [string]$Mode = 'Live',
    [switch]$Test
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../../..')).Path
$Godot = Get-ChildItem -Path (Join-Path $Root '.dependency/godot/Godot*win64_console.exe') -File -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
if (-not $Godot) {
    $Godot = (Get-Command godot -CommandType Application -ErrorAction Stop).Source
}
$Options = @('--path', '.')
if ($Test) {
    $Options += @('--headless', 'res://agent/test/visual/black_rubiks_cube/BlackRubiksCubeTest.tscn')
} else {
    $Options += @('--resolution', '1280x720', 'res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.tscn')
}
$Options += @('--', '--data-dir', '.godot/cube-preview/data')
if (-not $Test -and $Mode -ne 'Live') {
    $Options += "--cube-$($Mode.ToLowerInvariant())"
}

$Config = Join-Path $Root 'web/.env'
$Template = Join-Path $Root 'web/.env.example'
$OriginalAppData = $env:APPDATA
$Temporary = $false
Push-Location -LiteralPath $Root
try {
    $env:APPDATA = Join-Path $Root '.godot/cube-preview'
    [void][IO.Directory]::CreateDirectory($env:APPDATA)
    # The shared WebServer initializer reads the config even for isolated scenes.
    if (-not (Test-Path -LiteralPath $Config)) {
        # A second launch can create an identical copy of the template. Mark ours
        # with an inert comment so the cleanup cannot mistake theirs for ours.
        $Tag = [Text.Encoding]::UTF8.GetBytes("`n# Cube preview $([guid]::NewGuid())`n")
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
    $env:APPDATA = $OriginalAppData
    Pop-Location
    if ($Temporary -and (Test-Path -LiteralPath $Config -PathType Leaf)) {
        $Current = Get-Item -LiteralPath $Config -Force
        if (-not $Current.LinkType -and [System.Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes($Config), $Contents)) {
            Remove-Item -LiteralPath $Config
        }
    }
}
exit $Result

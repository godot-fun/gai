# Launch the standalone gallery, or run the particle tests with -Test.
[CmdletBinding()]
param([switch]$Test)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../../../..')).Path
$Godot = Get-ChildItem -Path (Join-Path $Root '.dependency/godot/Godot*win64_console.exe') -File -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
if (-not $Godot) {
    $Godot = (Get-Command godot -CommandType Application -ErrorAction Stop).Source
}
$AppData = $env:APPDATA
$Config = Join-Path $Root 'web/.env'
$Example = Join-Path $Root 'web/.env.example'
$Created = $false
$Options = @('--path', '.')
if ($Test) {
    $Options += @('--headless', 'res://agent/test/visual/particle_assembly_art/ParticleAssemblyArtTest.tscn')
} else {
    $Options += @('--resolution', '1280x720', 'res://agent/test/visual/particle_assembly_art/preview/TheatreGallery.tscn')
}

Push-Location -LiteralPath $Root
try {
    $env:APPDATA = Join-Path $Root '.godot/particle-preview'
    [void][IO.Directory]::CreateDirectory($env:APPDATA)
    # WebServer reads its local settings even for a standalone scene.
    # Never overwrite an existing file or remove one edited during playback.
    if (-not (Test-Path -LiteralPath $Config)) {
        $Hash = (Get-FileHash -LiteralPath $Example).Hash
        [IO.File]::Copy($Example, $Config, $false)
        $Birth = (Get-Item -LiteralPath $Config -Force).CreationTimeUtc
        $Created = $true
    }
    & $Godot @Options
    $Result = $LASTEXITCODE
} finally {
    $env:APPDATA = $AppData
    Pop-Location
    if ($Created -and (Test-Path -LiteralPath $Config -PathType Leaf)) {
        $Current = Get-Item -LiteralPath $Config -Force
        if ($Current.CreationTimeUtc -eq $Birth -and -not $Current.LinkType -and (Get-FileHash -LiteralPath $Config).Hash -eq $Hash) {
            Remove-Item -LiteralPath $Config
        }
    }
}
exit $Result

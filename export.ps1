# Run .\export.ps1 from Windows PowerShell or PowerShell 7.
param([string]$Godot)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
# Export once and reuse the Release paths selected by the extension manifest.
$runtime = & (Join-Path $root 'export_exe.ps1') -Godot $Godot

$archiveRoot = 'gai'
$dist = Join-Path $root 'dist'
$include = @('.agents', '.dependency\godot', '.dependency\node', '.dependency\python')
$webInclude = @(
    'src', 'node_modules', '.app_data\camoufox',
    'package.json', 'package-lock.json', 'tsconfig.json',
    # Ship the local service and MCP settings for first-run use. Check both files before distribution.
    '.env', 'mcp.json', '.gdignore'
)
# Keep both license files with the runtime. The FFmpeg SDK and source archive
# are outside the application file list.
$required = @(
    'Dependency.md',
    'AGENTS.md',
    'gai.exe',
    'LICENSE',
    '.dependency\manifest.json',
    '.godot\extension_list.cfg',
    'cpp\bin\LICENSE.LGPL'
) + $runtime

function Get-ReleaseRar {
    $command = Get-Command rar.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    foreach ($base in @($env:ProgramFiles, $env:ProgramW6432, ${env:ProgramFiles(x86)})) {
        if ($base -and (Test-Path -LiteralPath "$base\WinRAR\Rar.exe" -PathType Leaf)) {
            return "$base\WinRAR\Rar.exe"
        }
    }

    $cache = Join-Path $root '.dependency\rar\7.30'
    $exe = Join-Path $cache 'Rar.exe'
    if (Test-Path -LiteralPath $exe -PathType Leaf) { return $exe }

    Write-Host 'Downloading WinRAR 7.30 x64 from RARLAB...'
    $installer = Join-Path $stage 'winrar.exe'
    Invoke-WebRequest -UseBasicParsing -Uri 'https://www.rarlab.com/rar/winrar-x64-730.exe' -OutFile $installer
    $signature = Get-AuthenticodeSignature -LiteralPath $installer
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notlike 'CN=win.rar GmbH,*') {
        throw 'Invalid WinRAR publisher signature.'
    }

    # Skip the self-extractor stub of this pinned installer. Never run setup.
    $payload = Join-Path $stage 'payload.rar'
    $bytes = [IO.File]::ReadAllBytes($installer)
    $offset = [Text.Encoding]::ASCII.GetString($bytes).IndexOf("Rar!$([char]26)$([char]7)", [StringComparison]::Ordinal)
    if ($offset -lt 0) { throw 'Missing WinRAR payload.' }
    $stream = [IO.File]::Create($payload)
    try { $stream.Write($bytes, $offset, $bytes.Length - $offset) } finally { $stream.Dispose() }
    & "$env:SystemRoot\System32\tar.exe" -xf $payload -C $stage Rar.exe License.txt
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract Rar.exe.' }
    [IO.Directory]::CreateDirectory($cache) | Out-Null
    Copy-Item -LiteralPath "$stage\License.txt", "$stage\Rar.exe" -Destination $cache -Force
    return $exe
}

function Add-ReleaseEntry([IO.FileSystemInfo]$item) {
    $name = $item.FullName.Substring($root.Length + 1)
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked path: $name" }
    if ($item -is [IO.DirectoryInfo]) {
        # Only list empty directories. RAR would otherwise rescan their children.
        $children = $item.GetFileSystemInfos()
        if ($children.Count) {
            foreach ($child in $children) { Add-ReleaseEntry $child }
            return
        }
        $entries.Add($name, 0)
    } else {
        $entries.Add($name, $item.Length)
    }
}

function Test-ReleaseArchive {
    # Read UTF-8 independently of the current Windows console code page.
    $info = [Diagnostics.ProcessStartInfo]::new($rar, 'l -cfg- -scfr -p- "' + $archive + '"')
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $process = [Diagnostics.Process]::Start($info)
    $listing = $process.StandardOutput.ReadToEnd()
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw 'RAR listing failed.' }
    foreach ($line in $listing.Split([char]10)) {
        if ($line -match '^\s*\S+\s+(\d+)\s+\d+-\d+-\d+\s+\d+:\d+\s+(.+?)\r?$') {
            $name = $Matches[2]
            $size = [long]$Matches[1]
            if (!$name.StartsWith("$archiveRoot\")) { throw "Unexpected path: $name" }
            $key = $name.Substring($archiveRoot.Length + 1)
            if (!$entries.ContainsKey($key) -or $entries[$key] -ne $size) { throw "Unexpected entry or size: $name" }
            $entries.Remove($key) | Out-Null
        }
    }
    if ($entries.Count) { throw "Missing archive entries: $($entries.Count)" }
    & $rar t -cfg- -idq -p- $archive
    if ($LASTEXITCODE -ne 0) { throw "RAR integrity test failed ($LASTEXITCODE)." }
}

Push-Location -LiteralPath $root
$stage = Join-Path $dist ([guid]::NewGuid().ToString())
try {
    [IO.Directory]::CreateDirectory($stage) | Out-Null
    $rar = Get-ReleaseRar
    Write-Host "Using $rar"
    $entries = [Collections.Generic.Dictionary[string,long]]::new()
    foreach ($name in $required) {
        if (!(Test-Path -LiteralPath $name -PathType Leaf)) { throw "Missing file: $name" }
        Add-ReleaseEntry (Get-Item -LiteralPath $name -Force)
    }
    foreach ($name in $include) {
        if (!(Test-Path -LiteralPath $name -PathType Container)) { throw "Missing directory: $name" }
        Add-ReleaseEntry (Get-Item -LiteralPath $name -Force)
    }
    foreach ($name in $webInclude) {
        Add-ReleaseEntry (Get-Item -LiteralPath "web\$name" -Force)
    }

    $list = Join-Path $stage 'files.txt'
    [IO.File]::WriteAllLines($list, $entries.Keys, [Text.UTF8Encoding]::new($false))
    $filename = "${archiveRoot}-windows-$(Get-Date -Format yyyyMMdd-HHmmss).rar"
    $archive = Join-Path $stage $filename
    $output = Join-Path $dist $filename
    if (Test-Path -LiteralPath $output) { throw "Already exists: $output" }
    Write-Host "Compressing $($entries.Count) entries..."
    & $rar a -cfg- -idq -m5 -s -md128m "-ap$archiveRoot" -scfl $archive "@$list"
    if ($LASTEXITCODE -ne 0) { throw "RAR compression failed ($LASTEXITCODE)." }
    Write-Host 'Checking paths, sizes and archive integrity...'
    # Verify the staged archive against the original entry list before publishing it.
    Test-ReleaseArchive
    [IO.File]::Move($archive, $output)
    Write-Host "Verified: $output" -ForegroundColor Green
} finally {
    Pop-Location
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}

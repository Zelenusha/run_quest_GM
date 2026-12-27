# Shared safety and byte-preserving helpers. PowerShell 7 or later.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:CompanionPaths = @(
    'garrysmod/lua/menu/menu.lua',
    'garrysmod/lua/menu/run_quest/menu_companion.lua',
    'garrysmod/html/js/run_quest/menu_companion.js'
)

function Get-ContentHash([byte[]] $Bytes) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try { return [Convert]::ToHexString($algorithm.ComputeHash($Bytes)).ToLowerInvariant() }
    finally { $algorithm.Dispose() }
}

function Get-CheckedPath([string] $Root, [string] $RelativePath) {
    $absoluteRoot = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    $candidate = [IO.Path]::GetFullPath([IO.Path]::Combine($absoluteRoot, $RelativePath))
    if (-not $candidate.StartsWith($absoluteRoot + [IO.Path]::DirectorySeparatorChar,
        [StringComparison]::OrdinalIgnoreCase)) { throw "Path escapes intended root: $RelativePath" }
    # Do not let a junction or symlink redirect writes below a verified root.
    $cursor = $candidate
    while ($cursor -and $cursor.Length -ge $absoluteRoot.Length) {
        if (Test-Path -LiteralPath $cursor) {
            if ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Reparse point is not supported: $cursor"
            }
        }
        if ($cursor -eq $absoluteRoot) { break }
        $cursor = [IO.Path]::GetDirectoryName($cursor)
    }
    return $candidate
}

function Assert-GameStopped {
    $running = @(Get-Process -Name 'gmod', 'gmod_win64', 'hl2' -ErrorAction SilentlyContinue)
    if ($running.Count -gt 0) { throw 'Close Garry''s Mod before applying install or uninstall.' }
}

function Write-NewBytes([string] $Path, [byte[]] $Bytes) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null
    $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
    try { $stream.Write($Bytes, 0, $Bytes.Length) }
    finally { $stream.Dispose() }
}

function Write-Manifest([string] $Path, $Value) {
    $json = $Value | ConvertTo-Json -Depth 10
    [IO.File]::WriteAllText($Path, $json, [Text.UTF8Encoding]::new($false))
}

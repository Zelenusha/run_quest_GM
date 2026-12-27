#Requires -Version 7.0
[CmdletBinding()]
param(
    [string]$GameRoot='E:\SteamLibrary\steamapps\common\GarrysMod',
    [switch]$Apply
)
$ErrorActionPreference='Stop'
$repoRoot=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$source=(Resolve-Path -LiteralPath (Join-Path $repoRoot 'gamemodes\run_quest')).Path
$game=(Resolve-Path -LiteralPath $GameRoot).Path
$parent=(Resolve-Path -LiteralPath (Join-Path $game 'garrysmod\gamemodes')).Path
$target=[IO.Path]::GetFullPath((Join-Path $parent 'run_quest'))
if (-not $target.StartsWith($parent+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Target outside gamemodes' }
if (Test-Path -LiteralPath $target) {
    $item=Get-Item -LiteralPath $target -Force
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $item.Target -eq $source) { Write-Output "Already linked: $target -> $source"; return }
    throw "Existing target was not created by this development setup: $target"
}
Write-Output "JUNCTION $target -> $source"
if (-not $Apply) { Write-Output 'Dry run. Add -Apply to install the development link.'; return }
New-Item -ItemType Junction -Path $target -Target $source | Out-Null
Write-Output 'Installed. Source edits are immediately visible to Garry''s Mod.'

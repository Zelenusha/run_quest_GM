#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $ManifestPath,
    [switch] $Apply
)
. (Join-Path $PSScriptRoot 'CompanionFiles.ps1')

$manifestFile = (Resolve-Path -LiteralPath $ManifestPath).Path
$manifest = Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
if ($manifest.schemaVersion -ne 1 -or $manifest.packageVersion -ne '0.1.0') {
    throw 'Unsupported menu companion manifest.'
}
if ($manifest.patchedFile.relativePath -ne $script:CompanionPaths[0] -or
    $manifest.patchedFile.backupFile -ne 'menu.lua.original' -or
    @($manifest.addedFiles).Count -ne 2) { throw 'Unexpected manifest file list.' }
$gamePath = (Resolve-Path -LiteralPath $manifest.gameRoot).Path
$menuPath = Get-CheckedPath $gamePath $script:CompanionPaths[0]
$backupPath = Get-CheckedPath ([IO.Path]::GetDirectoryName($manifestFile)) 'menu.lua.original'
$backup = [IO.File]::ReadAllBytes($backupPath)
if ((Get-ContentHash $backup) -ne $manifest.patchedFile.originalSha256) {
    throw 'The original backup hash does not match the manifest.'
}
$menuHash = Get-ContentHash ([IO.File]::ReadAllBytes($menuPath))
if ($menuHash -ne $manifest.patchedFile.installedSha256 -and
    $menuHash -ne $manifest.patchedFile.originalSha256) {
    throw 'menu.lua changed after installation (for example a Steam update). Refusing to overwrite it. Review the backup and current source manually.'
}
$removals = @()
for ($index = 0; $index -lt 2; $index++) {
    $entry = $manifest.addedFiles[$index]
    if ($entry.relativePath -ne $script:CompanionPaths[$index + 1]) { throw 'Unexpected payload path.' }
    $target = Get-CheckedPath $gamePath $entry.relativePath
    if (Test-Path -LiteralPath $target) {
        if ((Get-ContentHash ([IO.File]::ReadAllBytes($target))) -ne $entry.installedSha256) {
            throw "Payload changed after installation. Refusing to remove it: $target"
        }
        $removals += $target
    }
}
Write-Output "RESTORE original bytes: $menuPath"
foreach ($target in $removals) { Write-Output "REMOVE exact payload file: $target" }
Write-Output "KEEP backup, manifest, empty directories, and any data/run_quest/menu_spike presets."
if (-not $Apply) {
    Write-Output 'Dry run only. No files written. Add -Apply after reviewing the plan.'
    return
}
Assert-GameStopped
# Recheck every target before the first write; partial removals may safely be resumed.
if ((Get-ContentHash ([IO.File]::ReadAllBytes($menuPath))) -ne $menuHash) {
    throw 'menu.lua changed during uninstall preparation.'
}
for ($index = 0; $index -lt 2; $index++) {
    $entry = $manifest.addedFiles[$index]
    $target = Get-CheckedPath $gamePath $entry.relativePath
    if (Test-Path -LiteralPath $target) {
        if ((Get-ContentHash ([IO.File]::ReadAllBytes($target))) -ne $entry.installedSha256) {
            throw 'Payload changed during uninstall preparation.'
        }
    }
}
[IO.File]::WriteAllBytes($menuPath, $backup)
foreach ($target in $removals) { Remove-Item -LiteralPath $target }
$manifest.status = 'uninstalled'
$manifest | Add-Member -NotePropertyName uninstalledUtc -NotePropertyValue ([DateTime]::UtcNow.ToString('o')) -Force
Write-Manifest $manifestFile $manifest
Write-Output 'Uninstalled. Original menu.lua restored byte for byte.'

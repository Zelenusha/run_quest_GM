#Requires -Version 7.0
[CmdletBinding()]
param(
    [string] $GameRoot = 'E:\SteamLibrary\steamapps\common\GarrysMod',
    [string] $StateRoot = (Join-Path $PSScriptRoot '.install-state'),
    [switch] $Apply
)
. (Join-Path $PSScriptRoot 'CompanionFiles.ps1')

$gamePath = (Resolve-Path -LiteralPath $GameRoot).Path
$menuPath = Get-CheckedPath $gamePath $script:CompanionPaths[0]
$original = [IO.File]::ReadAllBytes($menuPath)
$sourceText = [Text.Encoding]::UTF8.GetString($original)
if (-not $sourceText.Contains('include( "mainmenu.lua" )')) {
    throw 'Unexpected menu.lua layout. Review the current engine source before installing.'
}
if ($sourceText.Contains('BEGIN RUN_QUEST_MENU_COMPANION')) {
    throw 'A Run Quest menu companion marker already exists. Use its recorded manifest to uninstall.'
}
$bootstrap = @'

-- BEGIN RUN_QUEST_MENU_COMPANION 0.1.0
if file.Exists("menu/run_quest/menu_companion.lua", "LUA") then
    include("run_quest/menu_companion.lua")
end
-- END RUN_QUEST_MENU_COMPANION
'@
$patched = [byte[]] ($original + [Text.UTF8Encoding]::new($false).GetBytes("`r`n" + $bootstrap + "`r`n"))
$payloadNames = @('menu_companion.lua', 'menu_companion.js')
$operations = @()
for ($index = 1; $index -lt $script:CompanionPaths.Count; $index++) {
    $target = Get-CheckedPath $gamePath $script:CompanionPaths[$index]
    if (Test-Path -LiteralPath $target) { throw "Refusing to overwrite an existing payload: $target" }
    $payload = Join-Path (Join-Path $PSScriptRoot 'payload') $payloadNames[$index - 1]
    $bytes = [IO.File]::ReadAllBytes($payload)
    $operations += [pscustomobject]@{
        relativePath = $script:CompanionPaths[$index]
        path = $target
        bytes = $bytes
        installedSha256 = Get-ContentHash $bytes
    }
}

Write-Output "Menu companion 0.1.0 plan for: $gamePath"
Write-Output "PATCH $menuPath"
foreach ($operation in $operations) { Write-Output "CREATE $($operation.path)" }
Write-Output "Backup and manifest root: $([IO.Path]::GetFullPath($StateRoot))"
if (-not $Apply) {
    Write-Output 'Dry run only. No files written. Add -Apply after reviewing the plan.'
    return
}
Assert-GameStopped
if ((Get-ContentHash ([IO.File]::ReadAllBytes($menuPath))) -ne (Get-ContentHash $original)) {
    throw 'menu.lua changed while preparing the install.'
}

$installId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ') + '-' + [Guid]::NewGuid().ToString('N')
$statePath = Get-CheckedPath ([IO.Path]::GetFullPath($StateRoot)) $installId
$manifestPath = Get-CheckedPath $statePath 'manifest.json'
$backupPath = Get-CheckedPath $statePath 'menu.lua.original'
[IO.Directory]::CreateDirectory($statePath) | Out-Null
Write-NewBytes $backupPath $original
$manifest = [ordered]@{
    schemaVersion = 1
    packageVersion = '0.1.0'
    createdUtc = [DateTime]::UtcNow.ToString('o')
    status = 'prepared'
    gameRoot = $gamePath
    patchedFile = [ordered]@{
        relativePath = $script:CompanionPaths[0]
        originalSha256 = Get-ContentHash $original
        installedSha256 = Get-ContentHash $patched
        backupFile = 'menu.lua.original'
    }
    addedFiles = @($operations | ForEach-Object {
        [ordered]@{ relativePath = $_.relativePath; installedSha256 = $_.installedSha256 }
    })
}
Write-Manifest $manifestPath $manifest
try {
    foreach ($operation in $operations) { Write-NewBytes $operation.path $operation.bytes }
    [IO.File]::WriteAllBytes($menuPath, $patched)
    if ((Get-ContentHash ([IO.File]::ReadAllBytes($menuPath))) -ne $manifest.patchedFile.installedSha256) {
        throw 'Written menu.lua did not match the prepared hash.'
    }
    $manifest.status = 'installed'
    Write-Manifest $manifestPath $manifest
    Write-Output "Installed. Keep this manifest and backup: $manifestPath"
} catch {
    $manifest.status = 'install_failed'
    Write-Manifest $manifestPath $manifest
    Write-Warning "Install did not finish. Recover using Uninstall-MenuCompanion.ps1 -ManifestPath '$manifestPath' -Apply. The manifest supports partial installs."
    throw
}

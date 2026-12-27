#Requires -Version 7.0
# Runs only against a disposable fixture below experiments/menu. Does not launch GMod.
[CmdletBinding()]
param()
. (Join-Path $PSScriptRoot 'CompanionFiles.ps1')
$fixture = Get-CheckedPath $PSScriptRoot ('.validation-' + [Guid]::NewGuid().ToString('N'))
$fixtureGame = Get-CheckedPath $fixture 'game'
$fixtureState = Get-CheckedPath $fixture 'state'
$fixtureMenu = Get-CheckedPath $fixtureGame $script:CompanionPaths[0]
$original = [Text.UTF8Encoding]::new($false).GetBytes("-- disposable fixture`r`ninclude( `"mainmenu.lua`" )`r`n")
try {
    Write-NewBytes $fixtureMenu $original
    & (Join-Path $PSScriptRoot 'Install-MenuCompanion.ps1') -GameRoot $fixtureGame -StateRoot $fixtureState
    if (Test-Path -LiteralPath $fixtureState) { throw 'Dry run created installation state.' }
    & (Join-Path $PSScriptRoot 'Install-MenuCompanion.ps1') -GameRoot $fixtureGame -StateRoot $fixtureState -Apply
    $manifestFile = @(Get-ChildItem -LiteralPath $fixtureState -Filter 'manifest.json' -Recurse)[0].FullName
    $installed = [IO.File]::ReadAllBytes($fixtureMenu)
    $installedHash = Get-ContentHash $installed
    & (Join-Path $PSScriptRoot 'Uninstall-MenuCompanion.ps1') -ManifestPath $manifestFile
    if ((Get-ContentHash ([IO.File]::ReadAllBytes($fixtureMenu))) -ne $installedHash) {
        throw 'Uninstall dry run changed menu.lua.'
    }
    $fixtureJS = Get-CheckedPath $fixtureGame $script:CompanionPaths[2]
    $jsBytes = [IO.File]::ReadAllBytes($fixtureJS)
    [IO.File]::AppendAllText($fixtureJS, '/* changed by another owner */')
    $blocked = $false
    try { & (Join-Path $PSScriptRoot 'Uninstall-MenuCompanion.ps1') -ManifestPath $manifestFile -Apply }
    catch { $blocked = $_.Exception.Message -like 'Payload changed*' }
    if (-not $blocked) { throw 'Changed payload was not protected.' }
    if ((Get-ContentHash ([IO.File]::ReadAllBytes($fixtureMenu))) -ne $installedHash) {
        throw 'Uninstall wrote menu.lua before checking every payload.'
    }
    [IO.File]::WriteAllBytes($fixtureJS, $jsBytes)
    [IO.File]::AppendAllText($fixtureMenu, '-- simulated Steam update')
    $blocked = $false
    try { & (Join-Path $PSScriptRoot 'Uninstall-MenuCompanion.ps1') -ManifestPath $manifestFile -Apply }
    catch { $blocked = $_.Exception.Message -like 'menu.lua changed after installation*' }
    if (-not $blocked) { throw 'Updated engine file was not protected.' }
    [IO.File]::WriteAllBytes($fixtureMenu, $installed)
    & (Join-Path $PSScriptRoot 'Uninstall-MenuCompanion.ps1') -ManifestPath $manifestFile -Apply
    if ((Get-ContentHash ([IO.File]::ReadAllBytes($fixtureMenu))) -ne (Get-ContentHash $original)) {
        throw 'Uninstall did not restore original bytes.'
    }
    foreach ($relative in $script:CompanionPaths[1..2]) {
        if (Test-Path -LiteralPath (Get-CheckedPath $fixtureGame $relative)) { throw 'Payload remained after uninstall.' }
    }
    & (Join-Path $PSScriptRoot 'Uninstall-MenuCompanion.ps1') -ManifestPath $manifestFile -Apply
    Write-Output 'PASS: dry runs, install/uninstall byte round-trip, changed payload protection, engine update protection, repeated uninstall.'
} finally {
    if (Test-Path -LiteralPath $fixture) {
        $verifiedFixture = (Resolve-Path -LiteralPath $fixture).Path
        $expectedPrefix = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\') + '\.validation-'
        if ($verifiedFixture -ne $fixture -or -not $verifiedFixture.StartsWith($expectedPrefix, [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Fixture cleanup target failed workspace boundary verification.'
        }
        Remove-Item -LiteralPath $verifiedFixture -Recurse -Force
    }
}

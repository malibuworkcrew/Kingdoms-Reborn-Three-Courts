# Three Courts 1.0.0 for Kingdoms Reborn 253.260211
[CmdletBinding()]
param([Parameter(Position=0)][string]$GameRoot, [switch]$Remove, [switch]$CheckOnly)
$ErrorActionPreference = 'Stop'
$pakDir = 'PunCity\Content\Paks'
$appManifest = 'appmanifest_1307890.acf'
$modFile = 'PunCity-ThreeCourts_P.pak'
$expected = '0dd76958699244c7fd1ba834a4d3653bd943d180308d1295bc413ff111e49c71'
function Test-GameLayout([string]$Root) {
    return [IO.File]::Exists("$Root\KingdomsReborn.exe") -and
        [IO.File]::Exists("$Root\PunCity\Binaries\Win64\PrototypeCity-Win64-Shipping.exe") -and
        [IO.File]::Exists("$Root\$pakDir\PunCity-WindowsNoEditor.pak")
}
function Find-GameFolder {
    if ($GameRoot) {
        $root = (Get-Item -LiteralPath $GameRoot -Force).FullName
        if (-not (Test-GameLayout $root)) { throw "Choose the Kingdoms Reborn folder containing KingdomsReborn.exe. Could not verify $root" }
        return $root
    }
    $steamPaths = @()
    foreach ($key in @('HKCU:\Software\Valve\Steam','HKLM:\SOFTWARE\WOW6432Node\Valve\Steam','HKLM:\SOFTWARE\Valve\Steam')) {
        try {
            $val = Get-ItemProperty -LiteralPath $key -ErrorAction Stop
            $steamPaths += @($val.SteamPath, $val.InstallPath)
        } catch { }
    }
    $steamPaths += @([Environment]::GetFolderPath('ProgramFilesX86') + '\Steam')
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -eq [IO.DriveType]::Fixed) {
            $steamPaths += ($drive.Name + 'Steam')
            $steamPaths += ($drive.Name + 'SteamLibrary')
        }
    }
    $libraries = @($steamPaths)
    foreach ($dir in $steamPaths) {
        if (-not $dir) { continue }
        $vdf = "$dir\steamapps\libraryfolders.vdf"
        if ([IO.File]::Exists($vdf)) {
            foreach ($match in [regex]::Matches([IO.File]::ReadAllText($vdf), '(?im)^\s*"path"\s*"([^"]+)"')) {
                $libraries += $match.Groups[1].Value.Replace('\\','\')
            }
        }
    }
    $games = @{}
    foreach ($dir in $libraries) {
        if (-not $dir) { continue }
        $manifest = "$dir\steamapps\$appManifest"
        if (-not [IO.File]::Exists($manifest)) { continue }
        $entry = [IO.File]::ReadAllText($manifest)
        if ($entry -notmatch '(?im)^\s*"installdir"\s*"([^"\\/:]+)"') { continue }
        $name = $Matches[1]
        if ($name -eq '.' -or $name -eq '..') { continue }
        $root = [IO.Path]::GetFullPath("$dir\steamapps\common\$name")
        if (Test-GameLayout $root) { $games[$root] = $true }
    }
    if ($games.Count -eq 0) { throw 'Steam could not locate Kingdoms Reborn. Drag the game folder containing KingdomsReborn.exe onto the desired .cmd file.' }
    if ($games.Count -gt 1) {
        foreach ($candidate in $games.Keys) { Write-Host "  $candidate" }
        throw 'Multiple installations found. Drag the desired game folder onto the .cmd file.'
    }
    return @($games.Keys)[0]
}

function Test-Hash([string]$Path,[string]$Hash) {
    $reader=[IO.File]::OpenRead($Path)
    $algorithm=[Security.Cryptography.SHA256]::Create()
    try {return [BitConverter]::ToString($algorithm.ComputeHash($reader)).Replace('-','') -eq $Hash}
    finally {$algorithm.Dispose(); $reader.Dispose()}
}
function Start-Setup {
    Write-Host 'Kingdoms Reborn  |  Three Courts 1.0' -ForegroundColor Cyan
    if (-not $CheckOnly -and (Get-Process -Name 'PrototypeCity-Win64-Shipping','KingdomsReborn','PunCity' -ErrorAction SilentlyContinue)) {
        throw 'Close Kingdoms Reborn before installing or removing this mod.'
    }
    $root = Find-GameFolder
    Write-Host "Game folder  $root"
    $source = Join-Path $PSScriptRoot $modFile
    $dest = Join-Path "$root\$pakDir" $modFile
    $present = Test-Path -LiteralPath $dest
    if ($present) {
        $item = Get-Item -Force -LiteralPath $dest
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            -not (Test-Hash $dest $expected)) { throw "Unrecognized file at $dest. Left untouched." }
    }
    if ($Remove) {
        if (-not $present) { Write-Host 'This mod is already absent.';return }
        if ($CheckOnly) { Write-Host 'Ready for removal.';return }
        Remove-Item -LiteralPath $dest -ErrorAction Stop
        Write-Host 'Original roster restored. All save copies and their rewards are preserved.'
        return
    }
    $acf = [IO.Path]::GetFullPath("$root\..\..\$appManifest")
    if ([IO.File]::Exists($acf) -and [IO.File]::ReadAllText($acf) -notmatch '(?im)^\s*"buildid"\s*"21894337"') {
        throw 'This version targets Steam build 21894337 only.'
    }
    if (-not (Test-Hash "$root\PunCity\Binaries\Win64\PrototypeCity-Win64-Shipping.exe" '8F2653BA07D53C3E01EB68A3F0A9A5851EF96E84D42181A5DD7A279740D0033C')) {
        throw 'The local game version differs from the tested version. No change made.'
    }
    if (-not (Test-Hash $source $expected)) { throw 'Package checksum failed. Extract the full archive again.' }
    if ($present) { Write-Host 'Three Courts is installed and verified.'; return }
    $others = @(Get-ChildItem -LiteralPath "$root\$pakDir" -Force -File -Filter '*.pak' -Recurse |
        Where-Object { $_.Extension -eq '.pak' -and $_.Name -ne 'PunCity-WindowsNoEditor.pak' })
    if ($others.Count) { Write-Host 'Additional PAKs detected. Other roster or English language mods can override these names.' -ForegroundColor Yellow }
    if ($CheckOnly) { Write-Host 'Ready to install.';return }
    $temp = Join-Path "$root\$pakDir" ('ThreeCourts-' + [guid]::NewGuid().ToString('N') + '.tmp')
    [IO.File]::Copy($source,$temp,$false)
    try {
        if (-not (Test-Hash $temp $expected)) { throw 'Could not verify the copied file.' }
        [IO.File]::Move($temp,$dest)
    } finally {
        if ([IO.File]::Exists($temp)) { Remove-Item -LiteralPath $temp -ErrorAction SilentlyContinue }
    }
    Write-Host 'Installed. Use English and choose Sogdians, Karelians or Nanyue.' -ForegroundColor Green
    Write-Host 'These use the Emirates, Norsemen and Shogunate slots, respectively.'
    Write-Host 'Once you have founded a town, leave 3 free card slots. Save and exit.'
    Write-Host 'Host runs Founding.cmd once and loads the new CivPacks save for the bonuses.'
}
try { Start-Setup } catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }
exit 0

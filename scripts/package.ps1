# Builds the relay helper and packs the mod plus helper into dist\DSCoopProbe-<version>.zip.
# Unzip into ...\DeconstructionSim\Binaries\Win64\ue4ss\Mods\ (UE4SS must already be installed).
#
# -WithUE4SS also makes dist\DSCoop-friend-<version>.zip: your own UE4SS setup (dll, settings, mods)
# plus this mod, without dumps or logs. A friend unzips it straight into ...\DeconstructionSim\Binaries\Win64\
param(
    [switch]$WithUE4SS,
    [string]$GameWin64 = 'C:\Program Files (x86)\Steam\steamapps\common\Deconstruction Simulator\DeconstructionSim\Binaries\Win64'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$version = ((Get-Content "$root\mod\DSCoopProbe\Scripts\main.lua" -TotalCount 1) -replace '^-- DSCoopProbe (v\d+).*', '$1')

dotnet build "$root\relay\DSCoopRelay" -c Release --nologo -v quiet
if ($LASTEXITCODE -ne 0) { throw 'relay build failed' }

$stage = Join-Path $root 'dist\stage'
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$stage\DSCoopProbe\Scripts", "$stage\DSCoopProbe\relay" | Out-Null
Copy-Item "$root\mod\DSCoopProbe\Scripts\main.lua" "$stage\DSCoopProbe\Scripts\"
Copy-Item "$root\mod\DSCoopProbe\enabled.txt" "$stage\DSCoopProbe\"
$bin = "$root\relay\DSCoopRelay\bin\Release\net48"
foreach ($f in 'DSCoopRelay.exe', 'DSCoopRelay.exe.config', 'Facepunch.Steamworks.Win64.dll', 'steam_api64.dll') {
    Copy-Item "$bin\$f" "$stage\DSCoopProbe\relay\"
}

$zip = Join-Path $root "dist\DSCoopProbe-$version.zip"
Remove-Item $zip -Force -ErrorAction SilentlyContinue
Compress-Archive -Path "$stage\DSCoopProbe" -DestinationPath $zip
Write-Host "made $zip"

if ($WithUE4SS) {
    $src = Join-Path $GameWin64 'ue4ss'
    if (-not (Test-Path "$src\UE4SS.dll")) { throw "no UE4SS found in $GameWin64" }
    $friend = Join-Path $root 'dist\friend'
    Remove-Item $friend -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force "$friend\ue4ss" | Out-Null
    Copy-Item "$GameWin64\dwmapi.dll" $friend
    foreach ($f in 'UE4SS.dll', 'UE4SS-settings.ini', 'LICENSE') { Copy-Item "$src\$f" "$friend\ue4ss\" }
    # every mod except ours (that one comes clean from the stage), and no logs or dumps from any mod
    Copy-Item "$src\Mods" "$friend\ue4ss\Mods" -Recurse
    Remove-Item "$friend\ue4ss\Mods\DSCoopProbe" -Recurse -Force
    Get-ChildItem "$friend\ue4ss\Mods" -Recurse -File -Include '*.log', 'ids_*.txt', 'rec_latest.txt', 'hooks_failed.txt', 'net_*.txt', 'relay_log.txt', '*_backup.lua' |
        Remove-Item -Force
    Copy-Item "$stage\DSCoopProbe" "$friend\ue4ss\Mods\DSCoopProbe" -Recurse
    $fzip = Join-Path $root "dist\DSCoop-friend-$version.zip"
    Remove-Item $fzip -Force -ErrorAction SilentlyContinue
    Compress-Archive -Path "$friend\*" -DestinationPath $fzip
    Remove-Item $friend -Recurse -Force
    Write-Host ("made {0} ({1:N1} MB)" -f $fzip, ((Get-Item $fzip).Length / 1MB))
}
Remove-Item $stage -Recurse -Force

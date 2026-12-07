# Builds the relay helper and packs the mod plus helper into dist\DSCoopProbe-<version>.zip.
# Unzip into ...\DeconstructionSim\Binaries\Win64\ue4ss\Mods\ (UE4SS must already be installed).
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
Remove-Item $stage -Recurse -Force
Write-Host "made $zip"

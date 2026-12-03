# Baut das Spiel für Windows als ZIP zum Weitergeben:
#   build/Amt-und-Ordnung-v<Version>-Windows.zip
#     Amt-und-Ordnung/AmtUndOrdnung.exe   (Spiel samt aller Assets in einer Datei)
#     Amt-und-Ordnung/LIESMICH.txt
#     Amt-und-Ordnung/Lizenzen/           (Schriftlizenzen)
#
#   powershell -ExecutionPolicy Bypass -File tools/release/build_windows.ps1 [-Version 0.4]
#
# Braucht die Godot-Export-Vorlagen passend zur Godot-Version (Editor: Editor ->
# Export-Vorlagen verwalten, oder die .tpz von github.com/godotengine/godot/releases).
param([string]$Version = '0.4')

$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$out = Join-Path $root 'build\windows\Amt-und-Ordnung'
$zip = Join-Path $root "build\Amt-und-Ordnung-v$Version-Windows.zip"

if (Test-Path $out) { Remove-Item -Recurse -Force $out }
New-Item -ItemType Directory -Force $out | Out-Null

# Konsolenfassung bevorzugen; bei der Fensterfassung wartet erst die Pipe aufs Ende
$godot = Get-Command godot_console -ErrorAction SilentlyContinue
if ($null -eq $godot) { $godot = Get-Command godot }
& $godot.Source --headless --path "$root" --export-release 'Windows' (Join-Path $out 'AmtUndOrdnung.exe') | Out-Host
if (-not (Test-Path (Join-Path $out 'AmtUndOrdnung.exe'))) {
    throw 'Export fehlgeschlagen - sind die Export-Vorlagen installiert?'
}

Copy-Item (Join-Path $PSScriptRoot 'LIESMICH.txt') $out
$lic = New-Item -ItemType Directory -Force (Join-Path $out 'Lizenzen')
Copy-Item (Join-Path $root 'assets\fonts\OFL-*.txt') $lic

if (Test-Path $zip) { Remove-Item -Force $zip }
Compress-Archive -Path $out -DestinationPath $zip
$mb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
Write-Host "Fertig: $zip ($mb MB)"

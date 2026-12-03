# Netzpartie im Zeitraffer: ein Host und zwei Clients auf diesem Rechner, ohne Fenster.
# Bots spielen alle Plätze; mit -Klicks spielen zufällige Klicks die Menschen-Plätze
# (testet Dialoge, Zielwahl, Formfehler über das Netz).
#
#   powershell -ExecutionPolicy Bypass -File tests/net_smoke.ps1 [-Klicks] [-Seed 5]
#
# Erwartung: drei Zeilen mit Exit 0 und am Ende "NETZTEST: OK".
param([switch]$Klicks, [int]$Port = 24750, [int]$Seed = 5, [int]$Timeout = 400)

$root = Split-Path -Parent $PSScriptRoot
$log = Join-Path $env:TEMP 'amt-und-ordnung-netztest'
New-Item -ItemType Directory -Force $log | Out-Null
$sim = ''
if ($Klicks) { $sim = ' --human-sim' }

function Start-GodotInstance([string]$name, [string]$userArgs) {
    $argLine = "--headless --path `"$root`" -- $userArgs$sim"
    $p = Start-Process godot -ArgumentList $argLine -PassThru -NoNewWindow `
        -RedirectStandardOutput (Join-Path $log "$name.txt") `
        -RedirectStandardError (Join-Path $log "$name-fehler.txt")
    $null = $p.Handle   # sonst liefert PowerShell 5.1 keinen Exit-Code
    return $p
}

$runs = [ordered]@{}
$runs['host'] = Start-GodotInstance 'host' "--host --port=$Port --wait-players=2 --smoke --seed=$Seed --name=Host"
Start-Sleep -Seconds 3
$runs['anna'] = Start-GodotInstance 'anna' "--join=127.0.0.1:$Port --smoke --name=Anna"
$runs['ben'] = Start-GodotInstance 'ben' "--join=127.0.0.1:$Port --smoke --name=Ben"

$runs.Values | Wait-Process -Timeout $Timeout -ErrorAction SilentlyContinue

$ok = $true
foreach ($name in $runs.Keys) {
    $p = $runs[$name]
    if (-not $p.HasExited) {
        Stop-Process -Id $p.Id -Force
        Write-Host ("{0,-5} hängt nach {1} s" -f $name, $Timeout)
        $ok = $false
        continue
    }
    $lines = Get-Content (Join-Path $log "$name.txt") |
        Select-String -Pattern 'Sieger|Smoke-Test|FEHLER|Verbindung verloren' |
        ForEach-Object { $_.Line.Trim() }
    Write-Host ("{0,-5} Exit {1}   {2}" -f $name, $p.ExitCode, ($lines -join '  |  '))
    if ($p.ExitCode -ne 0) { $ok = $false }
}

if ($ok) {
    Write-Host 'NETZTEST: OK'
    exit 0
}
Write-Host "NETZTEST: FEHLGESCHLAGEN (Logs in $log)"
exit 1

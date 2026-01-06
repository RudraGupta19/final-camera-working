param(
  [int]$BridgePort = 8083
)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }
$bridgeDir = Join-Path $root "tools\worker_bridge"
$pidFile = Join-Path $bridgeDir ".bridge.pid"
$killed = $false
if (Test-Path $pidFile) {
  try {
    $pid = Get-Content -Path $pidFile -ErrorAction SilentlyContinue
    if ($pid) { Stop-Process -Id $pid -Force; $killed = $true }
  } catch {}
}
if (-not $killed) {
  $procs = Get-Process -Name "worker_bridge" -ErrorAction SilentlyContinue
  foreach ($pr in $procs) {
    try { Stop-Process -Id $pr.Id -Force; $killed = $true } catch {}
  }
}
if (Test-Path $pidFile) {
  try { Remove-Item $pidFile -Force } catch {}
}
Write-Output ("bridgeStopped=" + [bool]$killed)
$nanoPidFile = Join-Path $root ".nano_bridge.pid"
$nanoKilled = $false
if (Test-Path $nanoPidFile) {
  try {
    $pid2 = Get-Content -Path $nanoPidFile -ErrorAction SilentlyContinue
    if ($pid2) { Stop-Process -Id $pid2 -Force; $nanoKilled = $true }
  } catch {}
}
if (-not $nanoKilled) {
  try {
    $ps = Get-CimInstance Win32_Process -Filter "Name='python.exe' OR Name='py.exe'"
    foreach ($pp in $ps) {
      $cl = $pp.CommandLine
      if ($cl -and ($cl -like "*serial_keybridge.py*")) {
        try { Stop-Process -Id $pp.ProcessId -Force; $nanoKilled = $true } catch {}
      }
    }
  } catch {}
}
if (Test-Path $nanoPidFile) {
  try { Remove-Item $nanoPidFile -Force } catch {}
}
Write-Output ("nanoBridgeStopped=" + [bool]$nanoKilled)

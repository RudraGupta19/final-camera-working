param(
  [int]$BridgePort = 8083,
  [int]$ControlPort = 8084,
  [string]$ExeName = "enciris_app.exe"
)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }
$bridgePidFile = Join-Path $root ".bridge.pid"
$legacyBridgePidFile = Join-Path (Join-Path $root "tools\worker_bridge") ".bridge.pid"
$killed = $false
if (Test-Path $bridgePidFile) {
  try {
    $pid = Get-Content -Path $bridgePidFile -ErrorAction SilentlyContinue
    if ($pid) { Stop-Process -Id $pid -Force; $killed = $true }
  } catch {}
}
if (-not $killed -and (Test-Path $legacyBridgePidFile)) {
  try {
    $pid = Get-Content -Path $legacyBridgePidFile -ErrorAction SilentlyContinue
    if ($pid) { Stop-Process -Id $pid -Force; $killed = $true }
  } catch {}
}
if (-not $killed) {
  $procs = Get-Process -Name "worker_bridge" -ErrorAction SilentlyContinue
  foreach ($pr in $procs) {
    try { Stop-Process -Id $pr.Id -Force; $killed = $true } catch {}
  }
}
if (Test-Path $bridgePidFile) { try { Remove-Item $bridgePidFile -Force } catch {} }
if (Test-Path $legacyBridgePidFile) { try { Remove-Item $legacyBridgePidFile -Force } catch {} }
Write-Output ("bridgeStopped=" + [bool]$killed)
$controlPidFile = Join-Path $root ".control.pid"
$legacyControlPidFile = Join-Path (Join-Path $root "control-service") ".control.pid"
$controlKilled = $false
if (Test-Path $controlPidFile) {
  try {
    $pidC = Get-Content -Path $controlPidFile -ErrorAction SilentlyContinue
    if ($pidC) { Stop-Process -Id $pidC -Force; $controlKilled = $true }
  } catch {}
}
if (-not $controlKilled) {
  $procsC = Get-Process -Name "control-service" -ErrorAction SilentlyContinue
  foreach ($pr in $procsC) {
    try { Stop-Process -Id $pr.Id -Force; $controlKilled = $true } catch {}
  }
}
if (Test-Path $controlPidFile) { try { Remove-Item $controlPidFile -Force } catch {} }
if (Test-Path $legacyControlPidFile) {
  try { Remove-Item $legacyControlPidFile -Force } catch {}
}
Write-Output ("controlServiceStopped=" + [bool]$controlKilled)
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

$appKilled = $false
try {
  $baseExeName = [System.IO.Path]::GetFileNameWithoutExtension($ExeName)
  if ($baseExeName) {
    $apps = Get-Process -Name $baseExeName -ErrorAction SilentlyContinue
    foreach ($p in $apps) {
      try { Stop-Process -Id $p.Id -Force; $appKilled = $true } catch {}
    }
  }
} catch {}
Write-Output ("appStopped=" + [bool]$appKilled)

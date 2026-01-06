param(
  [int]$BridgePort = 8083,
  [string]$NanoComPort = $null,
  [switch]$SkipNano,
  [switch]$ShowNano,
  [switch]$RunBinary,
  [switch]$ServiceOnly,
  [string]$ExeDir = $null,
  [string]$ExeName = "edlife_ccu_frontend.exe"
)
$ErrorActionPreference = "Stop"
$_bridgeStartedByScript = $false
$_bridgeProc = $null
$_bridgePidFile = Join-Path $PSScriptRoot "tools\worker_bridge\.bridge.pid"
$_nanoStartedByScript = $false
$_nanoProc = $null
$_nanoPidFile = Join-Path $PSScriptRoot ".nano_bridge.pid"
function Test-PortOpen {
  param([string]$Hostname,[int]$Port)
  try {
    $c = New-Object System.Net.Sockets.TcpClient
    $c.Connect($Hostname,$Port)
    $c.Close()
    return $true
  } catch {
    return $false
  }
}
$root = $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }
if (-not (Get-Command go -ErrorAction SilentlyContinue)) { throw "go not found" }
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw "flutter not found" }
$pythonExe = $null
# Prefer the Windows Python launcher if available
if (Get-Command py -ErrorAction SilentlyContinue) {
  $pythonExe = "py"
} elseif (Get-Command python -ErrorAction SilentlyContinue) {
  try {
    $src = (Get-Command python -ErrorAction SilentlyContinue).Source
    if ($src -and ($src -notlike "*WindowsApps*")) {
      $pythonExe = "python"
    }
  } catch { }
}
if (-not $pythonExe) {
  $pyLocal = Join-Path $env:LocalAppData "Programs\Python\Python312\python.exe"
  if (Test-Path $pyLocal) { $pythonExe = $pyLocal }
}
$bridgeDir = Join-Path $root "tools\worker_bridge"
if (-not (Test-Path $bridgeDir)) { throw "bridge directory missing: $bridgeDir" }
$portOpen = Test-PortOpen -Hostname "127.0.0.1" -Port $BridgePort
if (-not $portOpen) {
  Push-Location $bridgeDir
  try {
    go mod tidy
    go build -o worker_bridge.exe .
    $p = Start-Process -FilePath ".\worker_bridge.exe" -WorkingDirectory $bridgeDir -WindowStyle Minimized -PassThru
    $_bridgeProc = $p
    $_bridgeStartedByScript = $true
    Set-Content -Path $_bridgePidFile -Value $p.Id -Force
  } finally {
    Pop-Location
  }
  $deadline = (Get-Date).AddSeconds(20)
  while (-not (Test-PortOpen -Hostname "127.0.0.1" -Port $BridgePort) -and (Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 250
  }
  if (-not (Test-PortOpen -Hostname "127.0.0.1" -Port $BridgePort)) { throw "bridge failed to start" }
}
if ($pythonExe -and (-not $SkipNano)) {
  $nanoScript = Join-Path $root "serial_keybridge.py"
  if (Test-Path $nanoScript) {
    $args = @($nanoScript)
    if ($NanoComPort) { $args += $NanoComPort }
    if ($ShowNano) {
      $p2 = Start-Process -FilePath $pythonExe -ArgumentList $args -WorkingDirectory $root -PassThru -NoNewWindow
    } else {
      $p2 = Start-Process -FilePath $pythonExe -ArgumentList $args -WorkingDirectory $root -WindowStyle Minimized -PassThru
    }
    $_nanoProc = $p2
    $_nanoStartedByScript = $true
    Set-Content -Path $_nanoPidFile -Value $p2.Id -Force
    Start-Sleep -Milliseconds 200
  }
}
if ($ServiceOnly) {
  # Start services only; leave them running and exit without cleanup
  if (-not $portOpen) { Write-Output "bridge started" }
  if ($pythonExe -and (-not $SkipNano)) { Write-Output "nano bridge started" }
  return
}
elseif ($RunBinary) {
  if (-not $ExeDir) {
    $ExeDir = Join-Path $root "build\windows\x64\runner\Debug"
  }
  $exePath = Join-Path $ExeDir $ExeName
  if (-not (Test-Path $exePath)) {
    Push-Location $root
    try { flutter build windows -v } finally { Pop-Location }
  }
  if (-not (Test-Path $exePath)) { throw "binary not found: $exePath" }
  $p3 = Start-Process -FilePath $exePath -WorkingDirectory $ExeDir -PassThru
  Wait-Process -Id $p3.Id
} else {
  Push-Location $root
  try {
    flutter run -d windows -v
  } finally {
    Pop-Location
  }
}
if (-not $ServiceOnly -and $_bridgeStartedByScript -and $_bridgeProc -ne $null) {
  try {
    Stop-Process -Id $_bridgeProc.Id -Force
  } catch {}
}
if (-not $ServiceOnly -and (Test-Path $_bridgePidFile)) {
  try { Remove-Item $_bridgePidFile -Force } catch {}
}
if (-not $ServiceOnly -and $_nanoStartedByScript -and $_nanoProc -ne $null) {
  try {
    Stop-Process -Id $_nanoProc.Id -Force
  } catch {}
}
if (-not $ServiceOnly -and (Test-Path $_nanoPidFile)) {
  try { Remove-Item $_nanoPidFile -Force } catch {}
}

param(
  [int]$BridgePort = 8083,
  [int]$ControlPort = 8084,
  [string]$NanoComPort = $null,
  [switch]$SkipNano,
  [switch]$ShowNano,
  [switch]$RunBinary,
  [switch]$ServiceOnly,
  [switch]$NoBuild,
  [switch]$Watchdog,
  [switch]$GuiServices,
  [switch]$MakePackage,
  [string]$PackageDir = $null,
  [string]$BridgeExe = $null,
  [string]$ControlExe = $null,
  [string]$ControlConfig = $null,
  [string]$ExeDir = $null,
  [string]$ExeName = "enciris_app.exe"
)
$ErrorActionPreference = "Stop"
$_bridgeStartedByScript = $false
$_bridgeProc = $null
$_bridgePidFile = Join-Path $PSScriptRoot ".bridge.pid"
$_controlStartedByScript = $false
$_controlProc = $null
$_controlPidFile = Join-Path $PSScriptRoot ".control.pid"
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
$defaultPackageDir = Join-Path $root "dist\MedicalDevice"
if (-not $PackageDir) { $PackageDir = $defaultPackageDir }
$needsGo = (-not $NoBuild)
$needsFlutter = (-not $NoBuild) -and (-not $RunBinary -or (-not $ExeDir))
if ($needsGo -and (-not (Get-Command go -ErrorAction SilentlyContinue))) { throw "go not found" }
if (($needsFlutter -or (-not $RunBinary -and -not $ServiceOnly)) -and (-not (Get-Command flutter -ErrorAction SilentlyContinue))) { throw "flutter not found" }
$pythonExe = $null
# Prefer a bundled Python if present (for self-contained kiosk packages)
$bundledCandidates = @(
  (Join-Path $root "python\pythonw.exe"),
  (Join-Path $root "python\python.exe"),
  (Join-Path $root "Services\python\pythonw.exe"),
  (Join-Path $root "Services\python\python.exe"),
  (Join-Path $root "App\python\pythonw.exe"),
  (Join-Path $root "App\python\python.exe")
)
foreach ($c in $bundledCandidates) {
  if (-not $pythonExe -and (Test-Path $c)) { $pythonExe = $c }
}
if (-not $pythonExe) {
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
}
if (-not $pythonExe) {
  $pyLocal = Join-Path $env:LocalAppData "Programs\Python\Python312\python.exe"
  if (Test-Path $pyLocal) { $pythonExe = $pyLocal }
}

function Ensure-Dir {
  param([string]$Path)
  if (-not (Test-Path $Path)) {
    New-Item -ItemType Directory -Path $Path -Force | Out-Null
  }
}
function Reset-Dir {
  param([string]$Path)
  if (Test-Path $Path) {
    Remove-Item -Path $Path -Recurse -Force -ErrorAction SilentlyContinue
  }
  New-Item -ItemType Directory -Path $Path -Force | Out-Null
}
function Copy-Tree {
  param([string]$From,[string]$To)
  Reset-Dir -Path $To
  Copy-Item -Path (Join-Path $From "*") -Destination $To -Recurse -Force
}

if ($MakePackage) {
  $pkgRoot = $PackageDir
  $pkgApp = Join-Path $pkgRoot "App"
  $pkgServices = Join-Path $pkgRoot "Services"
  Reset-Dir -Path $pkgRoot
  Ensure-Dir -Path $pkgApp
  Ensure-Dir -Path $pkgServices

  if (-not $NoBuild) {
    Push-Location $root
    try { flutter build windows --release } finally { Pop-Location }
  }
  $releaseDir = Join-Path $root "build\windows\x64\runner\Release"
  if (-not (Test-Path $releaseDir)) { throw "windows release bundle missing: $releaseDir" }
  Copy-Tree -From $releaseDir -To $pkgApp

  $workerSrcDir = Join-Path $root "tools\worker_bridge"
  if (-not (Test-Path $workerSrcDir)) { throw "worker bridge source dir missing: $workerSrcDir" }
  Push-Location $workerSrcDir
  try {
    if (-not $NoBuild) {
      if (Test-Path (Join-Path $workerSrcDir "go.mod")) { go mod tidy }
      if ($GuiServices) {
        go build -ldflags "-H=windowsgui" -o (Join-Path $pkgServices "worker_bridge.exe") .
      } else {
        go build -o (Join-Path $pkgServices "worker_bridge.exe") .
      }
    } else {
      $built = Join-Path $workerSrcDir "worker_bridge.exe"
      if (-not (Test-Path $built)) { throw "worker_bridge.exe missing; rerun without -NoBuild" }
      Copy-Item -Path $built -Destination (Join-Path $pkgServices "worker_bridge.exe") -Force
    }
  } finally { Pop-Location }

  $controlSrcDir = Join-Path $root "control-service"
  if (-not (Test-Path $controlSrcDir)) { throw "control-service source dir missing: $controlSrcDir" }
  Push-Location $controlSrcDir
  try {
    if (-not $NoBuild) {
      if ($GuiServices) {
        go build -ldflags "-H=windowsgui" -o (Join-Path $pkgServices "control-service.exe") .
      } else {
        go build -o (Join-Path $pkgServices "control-service.exe") .
      }
    } else {
      $builtC = Join-Path $controlSrcDir "control-service.exe"
      if (-not (Test-Path $builtC)) { throw "control-service.exe missing; rerun without -NoBuild" }
      Copy-Item -Path $builtC -Destination (Join-Path $pkgServices "control-service.exe") -Force
    }
  } finally { Pop-Location }

  $cfg = Join-Path $controlSrcDir "config.json"
  if (Test-Path $cfg) {
    Copy-Item -Path $cfg -Destination (Join-Path $pkgServices "config.json") -Force
  }

  Copy-Item -Path (Join-Path $root "start_all.ps1") -Destination (Join-Path $pkgRoot "start_all.ps1") -Force
  $stopAll = Join-Path $root "stop_all.ps1"
  if (Test-Path $stopAll) { Copy-Item -Path $stopAll -Destination (Join-Path $pkgRoot "stop_all.ps1") -Force }
  $nanoSrc = Join-Path $root "serial_keybridge.py"
  if (Test-Path $nanoSrc) { Copy-Item -Path $nanoSrc -Destination (Join-Path $pkgRoot "serial_keybridge.py") -Force }

  Write-Output ("packageDir=" + $pkgRoot)
  return
}
$bridgeDir = $null
$bridgeExePath = $BridgeExe
if (-not $bridgeExePath) {
  $repoBridgeDir = Join-Path $root "tools\worker_bridge"
  $deployBridgeDir = Join-Path $root "Services"
  if (Test-Path $repoBridgeDir) {
    $bridgeDir = $repoBridgeDir
    $bridgeExePath = Join-Path $repoBridgeDir "worker_bridge.exe"
  } elseif (Test-Path $deployBridgeDir) {
    $bridgeDir = $deployBridgeDir
    $bridgeExePath = Join-Path $deployBridgeDir "worker_bridge.exe"
  } else {
    throw "bridge directory missing: expected tools\\worker_bridge or Services under $root"
  }
} else {
  $bridgeDir = Split-Path -Parent $bridgeExePath
}
$portOpen = Test-PortOpen -Hostname "127.0.0.1" -Port $BridgePort
if (-not $portOpen) {
  if (-not $NoBuild) {
    Push-Location $bridgeDir
    try {
      if (Test-Path (Join-Path $bridgeDir "go.mod")) {
        go mod tidy
      }
      if ($GuiServices) {
        go build -ldflags "-H=windowsgui" -o worker_bridge.exe .
      } else {
        go build -o worker_bridge.exe .
      }
    } finally {
      Pop-Location
    }
  }
  if (-not (Test-Path $bridgeExePath)) { throw "bridge exe not found: $bridgeExePath" }
  $p = Start-Process -FilePath $bridgeExePath -WorkingDirectory (Split-Path -Parent $bridgeExePath) -WindowStyle Minimized -PassThru
  $_bridgeProc = $p
  $_bridgeStartedByScript = $true
  try { Set-Content -Path $_bridgePidFile -Value $p.Id -Force } catch {}
  $deadline = (Get-Date).AddSeconds(20)
  while (-not (Test-PortOpen -Hostname "127.0.0.1" -Port $BridgePort) -and (Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 250
  }
  if (-not (Test-PortOpen -Hostname "127.0.0.1" -Port $BridgePort)) { throw "bridge failed to start" }
}
$controlDir = $null
$controlExePath = $ControlExe
if (-not $controlExePath) {
  $repoControlDir = Join-Path $root "control-service"
  $deployServicesDir = Join-Path $root "Services"
  if (Test-Path $repoControlDir) {
    $controlDir = $repoControlDir
    $controlExePath = Join-Path $repoControlDir "control-service.exe"
  } elseif (Test-Path $deployServicesDir) {
    $controlDir = $deployServicesDir
    $controlExePath = Join-Path $deployServicesDir "control-service.exe"
  } else {
    throw "control-service directory missing: expected control-service or Services under $root"
  }
} else {
  $controlDir = Split-Path -Parent $controlExePath
}
$controlConfigPath = $ControlConfig
if (-not $controlConfigPath) {
  $candidateA = Join-Path $controlDir "config.json"
  $candidateB = Join-Path $root "control-service\config.json"
  if (Test-Path $candidateA) {
    $controlConfigPath = $candidateA
  } elseif (Test-Path $candidateB) {
    $controlConfigPath = $candidateB
  } else {
    $controlConfigPath = "config.json"
  }
}
$controlPortOpen = Test-PortOpen -Hostname "127.0.0.1" -Port $ControlPort
if (-not $controlPortOpen) {
  if (-not $NoBuild) {
    Push-Location $controlDir
    try {
      if ($GuiServices) {
        go build -ldflags "-H=windowsgui" -o control-service.exe .
      } else {
        go build -o control-service.exe .
      }
    } finally {
      Pop-Location
    }
  }
  if (-not (Test-Path $controlExePath)) { throw "control-service exe not found: $controlExePath" }
  $pC = Start-Process -FilePath $controlExePath -ArgumentList "--config",$controlConfigPath -WorkingDirectory (Split-Path -Parent $controlExePath) -WindowStyle Minimized -PassThru
  $_controlProc = $pC
  $_controlStartedByScript = $true
  try { Set-Content -Path $_controlPidFile -Value $pC.Id -Force } catch {}
  $deadline = (Get-Date).AddSeconds(20)
  while (-not (Test-PortOpen -Hostname "127.0.0.1" -Port $ControlPort) -and (Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 250
  }
  if (-not (Test-PortOpen -Hostname "127.0.0.1" -Port $ControlPort)) { throw "control-service failed to start" }
}
if ($pythonExe -and (-not $SkipNano)) {
  $nanoScript = $null
  $nanoCandidates = @(
    (Join-Path $root "serial_keybridge.py"),
    (Join-Path $root "App\serial_keybridge.py"),
    (Join-Path $root "Services\serial_keybridge.py")
  )
  foreach ($c in $nanoCandidates) {
    if (-not $nanoScript -and (Test-Path $c)) {
      $nanoScript = $c
    }
  }
  if ($nanoScript) {
    $nanoDir = Split-Path -Parent $nanoScript
    $args = @($nanoScript)
    if ($NanoComPort) { $args += $NanoComPort }
    if ($ShowNano) {
      $p2 = Start-Process -FilePath $pythonExe -ArgumentList $args -WorkingDirectory $nanoDir -PassThru -NoNewWindow
    } else {
      $p2 = Start-Process -FilePath $pythonExe -ArgumentList $args -WorkingDirectory $nanoDir -WindowStyle Minimized -PassThru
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
  if (-not $controlPortOpen) { Write-Output "control-service started" }
  if ($pythonExe -and (-not $SkipNano)) { Write-Output "nano bridge started" }
  return
}
elseif ($RunBinary) {
  $candidates = @()
  if ($ExeDir) {
    $candidates += $ExeDir
  } else {
    $packagedAppDir = Join-Path $root "App"
    if (Test-Path $packagedAppDir) {
      $candidates += $packagedAppDir
    }
    $candidates += (Join-Path $root "build\windows\x64\runner\Debug")
    $candidates += (Join-Path $root "build\windows\x64\runner\Release")
    $candidates += (Join-Path $root "build\windows\x64\runner\Profile")
  }
  $foundExe = $null
  foreach ($dir in $candidates) {
    $p = Join-Path $dir $ExeName
    if (Test-Path $p) { $foundExe = $p; break }
  }
  if (-not $foundExe -and (-not $NoBuild)) {
    Push-Location $root
    try { flutter build windows -v } finally { Pop-Location }
    foreach ($dir in $candidates) {
      $p = Join-Path $dir $ExeName
      if (Test-Path $p) { $foundExe = $p; break }
    }
  }
  if (-not $foundExe) { throw "binary not found in: $($candidates -join ', ')" }
  $exeDirFinal = Split-Path -Parent $foundExe
  if ($Watchdog) {
    while ($true) {
      $p3 = Start-Process -FilePath $foundExe -WorkingDirectory $exeDirFinal -PassThru
      Wait-Process -Id $p3.Id
      Start-Sleep -Milliseconds 250
    }
  } else {
    $p3 = Start-Process -FilePath $foundExe -WorkingDirectory $exeDirFinal -PassThru
    Wait-Process -Id $p3.Id
  }
} else {
  Push-Location $root
  try {
    flutter run -d windows -v
  } finally {
    Pop-Location
  }
}
$noCleanup = ($ServiceOnly -or $Watchdog)
if (-not $noCleanup -and $_bridgeStartedByScript -and $_bridgeProc -ne $null) {
  try {
    Stop-Process -Id $_bridgeProc.Id -Force
  } catch {}
}
if (-not $noCleanup -and (Test-Path $_bridgePidFile)) {
  try { Remove-Item $_bridgePidFile -Force } catch {}
}
if (-not $noCleanup -and $_controlStartedByScript -and $_controlProc -ne $null) {
  try {
    Stop-Process -Id $_controlProc.Id -Force
  } catch {}
}
if (-not $noCleanup -and (Test-Path $_controlPidFile)) {
  try { Remove-Item $_controlPidFile -Force } catch {}
}
if (-not $noCleanup -and $_nanoStartedByScript -and $_nanoProc -ne $null) {
  try {
    Stop-Process -Id $_nanoProc.Id -Force
  } catch {}
}
if (-not $noCleanup -and (Test-Path $_nanoPidFile)) {
  try { Remove-Item $_nanoPidFile -Force } catch {}
}

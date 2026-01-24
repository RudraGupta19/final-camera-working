$ErrorActionPreference = "Stop"

$base = "http://127.0.0.1:8084"

Invoke-RestMethod -Method Post -Uri "$base/api/app/boot" | Out-Host
Invoke-RestMethod -Method Post -Uri "$base/api/record/start" | Out-Host
Start-Sleep -Seconds 6
Invoke-RestMethod -Method Post -Uri "$base/api/record/stop" | Out-Host


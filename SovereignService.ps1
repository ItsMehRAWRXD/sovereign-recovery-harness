#Requires -Version 5.1
#Requires -RunAsAdministrator
# SovereignService.ps1 — Register Sovereign as a Windows service
param(
    [ValidateSet("install","uninstall","start","stop","status")]
    [string]$Action = "status",
    [string]$ServiceName = "SovereignRuntime",
    [string]$InstallRoot = "C:\RawrXD",
    [string]$LogPath = "C:\RawrXD\Logs\service.log"
)

$ErrorActionPreference = "Stop"

$nssmPath = Join-Path $InstallRoot "bin\nssm.exe"
$pwshPath = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
if (-not $pwshPath) { $pwshPath = (Get-Command powershell -ErrorAction SilentlyContinue).Source }

function Test-Nssm {
    if (-not (Test-Path $nssmPath)) {
        Write-Host "[SERVICE] NSSM not found at $nssmPath" -ForegroundColor Yellow
        Write-Host "  Download from https://nssm.cc/download and place at $nssmPath" -ForegroundColor Gray
        return $false
    }
    return $true
}

function Install-Service {
    if (-not (Test-Nssm)) { return }
    $oneClick = Join-Path $InstallRoot "SovereignOneClick.ps1"
    if (-not (Test-Path $oneClick)) {
        Write-Error "SovereignOneClick.ps1 not found at $oneClick"
        return
    }

    $existing = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
    if ($existing) {
        Write-Host "[SERVICE] Service already exists. Removing old registration..." -ForegroundColor DarkGray
        & $nssmPath remove $ServiceName confirm 2>$null
        Start-Sleep -Seconds 1
    }

    $logDir = Split-Path $LogPath
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }

    & $nssmPath install $ServiceName $pwshPath "-NoProfile -ExecutionPolicy Bypass -File `"$oneClick`"" | Out-Null
    & $nssmPath set $ServiceName DisplayName "Sovereign Runtime Service" | Out-Null
    & $nssmPath set $ServiceName Description "Zero-dependency self-healing automation runtime" | Out-Null
    & $nssmPath set $ServiceName Start SERVICE_AUTO_START | Out-Null
    & $nssmPath set $ServiceName AppStdout $LogPath | Out-Null
    & $nssmPath set $ServiceName AppStderr $LogPath | Out-Null
    & $nssmPath set $ServiceName AppRotateFiles 1 | Out-Null
    & $nssmPath set $ServiceName AppRotateBytes 10485760 | Out-Null

    Write-Host "[SERVICE] Installed '$ServiceName' successfully." -ForegroundColor Green
    Write-Host "  Log: $LogPath" -ForegroundColor Gray
}

function Uninstall-Service {
    if (-not (Test-Nssm)) { return }
    $existing = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
    if (-not $existing) {
        Write-Host "[SERVICE] Service '$ServiceName' not found." -ForegroundColor Yellow
        return
    }
    Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue
    & $nssmPath remove $ServiceName confirm 2>$null
    Write-Host "[SERVICE] Uninstalled '$ServiceName'." -ForegroundColor Green
}

switch ($Action) {
    "install"   { Install-Service }
    "uninstall" { Uninstall-Service }
    "start"     { Start-Service -Name $ServiceName -ErrorAction SilentlyContinue; Write-Host "[SERVICE] Started." -ForegroundColor Green }
    "stop"      { Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue; Write-Host "[SERVICE] Stopped." -ForegroundColor Yellow }
    "status"    {
        $svc = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
        if ($svc) {
            Write-Host "[SERVICE] Name: $($svc.Name) | Status: $($svc.Status) | StartType: $($svc.StartType)" -ForegroundColor Cyan
        } else {
            Write-Host "[SERVICE] '$ServiceName' is not installed." -ForegroundColor Yellow
        }
    }
}

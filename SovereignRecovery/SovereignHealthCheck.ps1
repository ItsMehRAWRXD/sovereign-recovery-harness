#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Health Check - System readiness and dependency validator.
.DESCRIPTION
    Performs diagnostic checks on disk space, memory, PowerShell version,
    required directories, and network connectivity.
#>
param(
    [string]$ReportPath = 'C:\RawrXD\SovereignRecovery\health.json',
    [switch]$Fix
)

$checks = [System.Collections.Generic.List[hashtable]]::new()
function Add-Check([string]$name,[bool]$pass,[string]$detail,[scriptblock]$fixer=$null) {
    $checks.Add(@{ name=$name; pass=$pass; detail=$detail; fixer=$fixer })
}

$os = Get-CimInstance Win32_OperatingSystem
$disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
Add-Check 'OS Version' ($PSVersionTable.PSVersion -ge [version]'7.2') "PS $($PSVersionTable.PSVersion)"
Add-Check 'Disk Space' ($disk.FreeSpace -gt 1GB) "{0:N2} GB free" -f ($disk.FreeSpace/1GB)
Add-Check 'Memory' ($os.FreePhysicalMemory -gt 500MB/1KB) "{0:N0} MB free" -f ($os.FreePhysicalMemory/1KB)
Add-Check 'Admin Rights' ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators') "Running as administrator"
Add-Check 'ExecutionPolicy' ((Get-ExecutionPolicy) -in 'RemoteSigned','Unrestricted','Bypass') "Policy: $(Get-ExecutionPolicy)"

$requiredDirs = @('C:\RawrXD\SovereignRecovery','C:\RawrXD\SovereignRecovery\logs','C:\RawrXD\SovereignRecovery\archive')
foreach ($d in $requiredDirs) {
    $exists = Test-Path $d
    $detail = if($exists){'Exists'}else{'Missing'}
    Add-Check "Directory: $d" $exists $detail -fixer {
        New-Item -ItemType Directory -Path $d -Force | Out-Null
    }
}

Add-Check 'Network (localhost)' (Test-Connection 127.0.0.1 -Count 1 -Quiet) 'Loopback reachable'

# Self-update check
$updateCheck = if (Test-Path "$PSScriptRoot\.last_update.json") {
    try {
        $last = Get-Content "$PSScriptRoot\.last_update.json" -Raw | ConvertFrom-Json
        $age = ([datetime]::UtcNow - [datetime]::Parse($last.updatedAt)).TotalHours
        "Updated $([math]::Round($age,1))h ago (v$($last.fromVersion)->v$($last.toVersion))"
    } catch { 'Unknown' }
} else { 'Never updated' }
Add-Check 'Self-Update Status' ($updateCheck -ne 'Never updated') $updateCheck

$results = @{
    timestamp = [datetime]::UtcNow.ToString('o')
    overall = 'PASS'
    checks  = @()
}
foreach ($c in $checks) {
    if (-not $c.pass) {
        $results.overall = 'FAIL'
        if ($Fix -and $c.fixer) {
            try { & $c.fixer; $c.pass = $true; $c.detail = 'Fixed' } catch { $c.detail = "Fix failed: $($_.Exception.Message)" }
        }
    }
    $results.checks += @{ name=$c.name; pass=$c.pass; detail=$c.detail }
}

$results | ConvertTo-Json -Depth 3 | Set-Content $ReportPath -Encoding UTF8
Write-Host "Health check: $($results.overall) ($($results.checks.Count) checks)"
$results.checks | ForEach-Object {
    $icon = if ($_.pass) { '[PASS]' } else { '[FAIL]' }
    Write-Host "  $icon $($_.name): $($_.detail)"
}

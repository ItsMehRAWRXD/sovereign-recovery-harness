#Requires -Version 5.1
#Requires -RunAsAdministrator
# SovereignBootstrap.ps1 — First-time environment provisioning & validation
param(
    [string]$InstallRoot = "C:\RawrXD",
    [switch]$SkipTests,
    [switch]$StartServices
)

$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host "`n[BOOTSTRAP] $Message" -ForegroundColor Cyan
}

function Write-Ok {
    param([string]$Message)
    Write-Host "  [OK] $Message" -ForegroundColor Green
}

function Write-Warn {
    param([string]$Message)
    Write-Host "  [WARN] $Message" -ForegroundColor Yellow
}

function Write-Fail {
    param([string]$Message)
    Write-Host "  [FAIL] $Message" -ForegroundColor Red
}

Write-Step "Sovereign Framework Bootstrap Starting..."

# 1. PowerShell version check
if ($PSVersionTable.PSVersion.Major -lt 5) {
    Write-Fail "PowerShell 5.1 or later required. Found: $($PSVersionTable.PSVersion)"
    exit 1
}
Write-Ok "PowerShell version: $($PSVersionTable.PSVersion)"

# 2. .NET Framework check
$dotnet = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full\" -ErrorAction SilentlyContinue
if (-not $dotnet -or $dotnet.Release -lt 394254) {
    Write-Fail ".NET Framework 4.6.1 or later required."
    exit 1
}
Write-Ok ".NET Framework release: $($dotnet.Release)"

# 3. Create directory tree
$dirs = @(
    $InstallRoot
    "$InstallRoot\SwarmTest\NODE-01\InboundStream"
    "$InstallRoot\SwarmTest\NODE-01\Backups"
    "$InstallRoot\SwarmTest\NODE-01\Logs"
    "$InstallRoot\SwarmTest\NODE-01\Outbox"
    "$InstallRoot\SwarmTest\NODE-01\Errors"
    "$InstallRoot\SwarmTest\NODE-02\InboundStream"
    "$InstallRoot\SwarmTest\NODE-02\Backups"
    "$InstallRoot\SwarmTest\NODE-02\Logs"
    "$InstallRoot\SwarmTest\NODE-02\Outbox"
    "$InstallRoot\SwarmTest\NODE-02\Errors"
    "$InstallRoot\SwarmTest\NODE-03\InboundStream"
    "$InstallRoot\SwarmTest\NODE-03\Backups"
    "$InstallRoot\SwarmTest\NODE-03\Logs"
    "$InstallRoot\SwarmTest\NODE-03\Outbox"
    "$InstallRoot\SwarmTest\NODE-03\Errors"
    "$InstallRoot\Backups"
    "$InstallRoot\Restored"
    "$InstallRoot\InboundStream"
    "$InstallRoot\SovereignRecovery"
    "$InstallRoot\SovereignCopilot\src"
)

foreach ($d in $dirs) {
    if (-not (Test-Path $d)) {
        New-Item -ItemType Directory -Path $d -Force | Out-Null
    }
}
Write-Ok "Directory tree provisioned at $InstallRoot"

# 4. Verify critical source files exist
$required = @(
    "SovereignEngine.ps1"
    "SovereignNodeAgent.ps1"
    "SovereignServerBackend.ps1"
    "SovereignOneClick.ps1"
    "SovereignCli.ps1"
    "SovereignTestSuite.ps1"
    "SovereignConfig.ps1"
    "SovereignController.ps1"
    "SovereignMonitor.ps1"
    "SovereignSecurityGate.ps1"
    "SovereignHealthReport.ps1"
    "SovereignInstall.ps1"
    "SovereignTeardown.ps1"
    "SovereignUninstall.ps1"
    "SovereignProfiler.ps1"
    "SovereignIntegrityScan.ps1"
    "SovereignSkewAnalyzer.ps1"
    "SovereignCompaction.ps1"
    "SovereignFinalize.ps1"
    "SovereignStressTest.ps1"
    "SwarmAggregator.ps1"
    "SwarmLogRotator.ps1"
    "LocalSwarmSimulator.ps1"
    "Sovereign.psm1"
)

$missing = @()
foreach ($f in $required) {
    $p = Join-Path $InstallRoot $f
    if (-not (Test-Path $p)) { $missing += $f }
}

if ($missing.Count -gt 0) {
    Write-Warn "Missing source files: $($missing -join ', ')"
} else {
    Write-Ok "All $($required.Count) core source files present"
}

# 5. Syntax validation on critical files
Write-Step "Running syntax validation..."
$tokens = $null
$errors = $null
$enginePath = Join-Path $InstallRoot "SovereignEngine.ps1"
if (Test-Path $enginePath) {
    [System.Management.Automation.Language.Parser]::ParseFile($enginePath, [ref]$tokens, [ref]$errors) | Out-Null
    if ($errors.Count -eq 0) {
        Write-Ok "SovereignEngine.ps1 syntax valid"
    } else {
        Write-Fail "SovereignEngine.ps1 has $($errors.Count) syntax errors"
        foreach ($e in $errors) { Write-Host "    Line $($e.Extent.StartLineNumber): $($e.Message)" -ForegroundColor Red }
    }
}

# 6. Run test suite
if (-not $SkipTests -and (Test-Path (Join-Path $InstallRoot "SovereignTestSuite.ps1"))) {
    Write-Step "Executing test suite..."
    $testResult = pwsh -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallRoot "SovereignTestSuite.ps1") -Verbose
    $testResult | ForEach-Object { Write-Host $_ }
}

# 7. Register module path
$currentPaths = [Environment]::GetEnvironmentVariable("PSModulePath", "User")
if ($currentPaths -notlike "*$InstallRoot*") {
    $newPaths = ($currentPaths -split ";" | Where-Object { $_ }) + $InstallRoot -join ";"
    [Environment]::SetEnvironmentVariable("PSModulePath", $newPaths, "User")
    Write-Ok "Added $InstallRoot to PSModulePath"
} else {
    Write-Ok "PSModulePath already contains $InstallRoot"
}

# 8. Start services if requested
if ($StartServices) {
    Write-Step "Starting Sovereign services..."
    $oneClick = Join-Path $InstallRoot "SovereignOneClick.ps1"
    if (Test-Path $oneClick) {
        Start-Process -FilePath "pwsh.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$oneClick`"" -WindowStyle Hidden
        Write-Ok "SovereignOneClick.ps1 launched in background"
    }
}

Write-Step "Bootstrap complete. Environment ready."
Write-Host "  Install Root : $InstallRoot" -ForegroundColor Gray
Write-Host "  REST API     : http://localhost:8080" -ForegroundColor Gray
Write-Host "  CLI Tool     : .\SovereignCli.ps1" -ForegroundColor Gray
Write-Host "  Module Import: Import-Module $InstallRoot\Sovereign.psm1" -ForegroundColor Gray

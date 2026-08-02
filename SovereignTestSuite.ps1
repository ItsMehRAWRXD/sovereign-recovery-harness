#Requires -Version 5.1
# SovereignTestSuite.ps1 — Unit & integration tests for SovereignEngine
param([switch]$Verbose)

$ErrorActionPreference = "Stop"
$Script:SovereignRoot = "C:\RawrXD"
$EnginePath = Join-Path $Script:SovereignRoot "SovereignEngine.ps1"

if (-not (Test-Path $EnginePath)) { throw "SovereignEngine.ps1 not found at $EnginePath" }
. $EnginePath

$Engine = [SovereignEngine]::new()
$Pass = 0
$Fail = 0

function Assert-Equal {
    param($Expected, $Actual, $Name)
    if ($Expected -eq $Actual) {
        $script:Pass++
        if ($Verbose) { Write-Host "  [PASS] $Name" -ForegroundColor Green }
    } else {
        $script:Fail++
        Write-Host "  [FAIL] $Name | Expected: $Expected | Actual: $Actual" -ForegroundColor Red
    }
}

function Assert-True {
    param($Condition, $Name)
    if ($Condition) {
        $script:Pass++
        if ($Verbose) { Write-Host "  [PASS] $Name" -ForegroundColor Green }
    } else {
        $script:Fail++
        Write-Host "  [FAIL] $Name" -ForegroundColor Red
    }
}

Write-Host "`n=== SovereignEngine Test Suite ===" -ForegroundColor Cyan

# Test 1: HealScript — unterminated double quote
Write-Host "`n[Test 1] HealScript: Unterminated double quote" -ForegroundColor Yellow
$broken = 'Write-Host "hello'
$healed = $Engine.HealScript($broken)
Assert-True -Condition ($healed -match '"$') -Name "Appends closing double quote"

# Test 2: HealScript — missing closing brace
Write-Host "`n[Test 2] HealScript: Missing closing brace" -ForegroundColor Yellow
$broken = 'if ($true) { Get-Date '
$healed = $Engine.HealScript($broken)
Assert-True -Condition ($healed -match '\}\s*$') -Name "Appends closing brace"

# Test 3: HealScript — missing closing parenthesis
Write-Host "`n[Test 3] HealScript: Missing closing parenthesis" -ForegroundColor Yellow
$broken = 'Write-Host (Get-Date'
$healed = $Engine.HealScript($broken)
Assert-True -Condition ($healed -match '\)\s*$') -Name "Appends closing parenthesis"

# Test 4: HealScript — clean code passes through
Write-Host "`n[Test 4] HealScript: Clean code passthrough" -ForegroundColor Yellow
$clean = 'Get-Date | Select-Object -First 1'
$healed = $Engine.HealScript($clean)
Assert-Equal -Expected $clean -Actual $healed -Name "Clean code unchanged"

# Test 5: AssertSecurityGate — blocks Invoke-Expression
Write-Host "`n[Test 5] SecurityGate: Blocks Invoke-Expression" -ForegroundColor Yellow
$malicious = 'Invoke-Expression "Get-Date"'
$blocked = $Engine.AssertSecurityGate($malicious)
Assert-Equal -Expected $false -Actual $blocked -Name "Invoke-Expression blocked"

# Test 6: AssertSecurityGate — blocks iex
Write-Host "`n[Test 6] SecurityGate: Blocks iex alias" -ForegroundColor Yellow
$malicious = 'iex "Get-Date"'
$blocked = $Engine.AssertSecurityGate($malicious)
Assert-Equal -Expected $false -Actual $blocked -Name "iex blocked"

# Test 7: AssertSecurityGate — allows safe code
Write-Host "`n[Test 7] SecurityGate: Allows safe code" -ForegroundColor Yellow
$safe = 'Get-Process | Select-Object -First 5'
$allowed = $Engine.AssertSecurityGate($safe)
Assert-Equal -Expected $true -Actual $allowed -Name "Safe code allowed"

# Test 8: Execute — safe execution returns success
Write-Host "`n[Test 8] Execute: Safe execution returns success" -ForegroundColor Yellow
$safe = '1 + 1'
$result = $Engine.Execute($safe)
Assert-True -Condition ($result.Success -eq $true) -Name "Execution succeeded"
Assert-True -Condition ($result.Output -eq 2) -Name "Output is 2"
Assert-True -Condition ($result.LatencyMs -gt 0) -Name "Latency recorded"

# Test 9: Execute — blocked execution returns failure
Write-Host "`n[Test 9] Execute: Blocked execution returns failure" -ForegroundColor Yellow
$blocked = 'Invoke-Expression "1+1"'
$result = $Engine.Execute($blocked)
Assert-True -Condition ($result.Success -eq $false) -Name "Execution blocked"
Assert-True -Condition ($result.Error -like "*Security violation*") -Name "Error message correct"

# Test 10: Execute — self-healing execution
Write-Host "`n[Test 10] Execute: Self-healing execution" -ForegroundColor Yellow
$broken = 'if ($true) { 42 '
$result = $Engine.Execute($broken)
Assert-True -Condition ($result.Success -eq $true) -Name "Healed and executed"
Assert-True -Condition ($result.Output -eq 42) -Name "Output is 42"

# Summary
Write-Host "`n==============================================================================" -ForegroundColor DarkGray
Write-Host "                         TEST SUITE SUMMARY" -ForegroundColor Cyan
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "  Passed: $Pass" -ForegroundColor Green
Write-Host "  Failed: $Fail" -ForegroundColor $(if ($Fail -gt 0) { "Red" } else { "Gray" })
Write-Host "==============================================================================" -ForegroundColor DarkGray

if ($Fail -gt 0) { exit 1 } else { exit 0 }

#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Test Harness - Unit and integration test runner.
.DESCRIPTION
    Discovers test functions (named Test-*), runs them with
    isolation, captures output, and generates a summary report.
#>
param(
    [string]$TestDir   = 'C:\RawrXD\SovereignRecovery\tests',
    [string]$ReportPath= 'C:\RawrXD\SovereignRecovery\test_report.json'
)

function Discover-Tests {
    if (-not (Test-Path $TestDir)) { return @() }
    $tests = [System.Collections.Generic.List[hashtable]]::new()
    Get-ChildItem $TestDir -Filter '*.tests.ps1' | ForEach-Object {
        $content = Get-Content $_.FullName -Raw
        $matches = [regex]::Matches($content,'function\s+(Test-[\w]+)')
        foreach ($m in $matches) {
            $tests.Add(@{ name=$m.Groups[1].Value; file=$_.FullName })
        }
    }
    return $tests
}
function Run-Test([hashtable]$test) {
    $result = @{ name=$test.name; file=$test.file; status='pending'; durationMs=0; error=$null }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $job = Start-Job -ScriptBlock {
            param($file,$func)
            . $file
            & $func
        } -ArgumentList $test.file,$test.name
        if (Wait-Job $job -Timeout 30) {
            $out = Receive-Job $job
            Remove-Job $job
            $result.status = 'pass'
        } else {
            Stop-Job $job; Remove-Job $job
            throw "Timeout"
        }
    } catch {
        $result.status = 'fail'
        $result.error = $_.Exception.Message
    }
    $sw.Stop()
    $result.durationMs = $sw.ElapsedMilliseconds
    return $result
}
function Run-AllTests {
    $tests = Discover-Tests
    $results = [System.Collections.Generic.List[hashtable]]::new()
    $pass = 0; $fail = 0
    foreach ($t in $tests) {
        $r = Run-Test $t
        $results.Add($r)
        if ($r.status -eq 'pass') { $pass++ } else { $fail++ }
        $icon = if ($r.status -eq 'pass') { '[PASS]' } else { '[FAIL]' }
        Write-Host "$icon $($r.name) ($($r.durationMs)ms)"
        if ($r.error) { Write-Warning "  $($r.error)" }
    }
    $report = @{
        timestamp = [datetime]::UtcNow.ToString('o')
        total     = $results.Count
        passed    = $pass
        failed    = $fail
        tests     = $results
    }
    $report | ConvertTo-Json -Depth 5 | Set-Content $ReportPath -Encoding UTF8
    Write-Host "Test run complete: $pass passed, $fail failed out of $($results.Count)"
}
Run-AllTests

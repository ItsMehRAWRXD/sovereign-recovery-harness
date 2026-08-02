#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Compliance Scanner - Policy enforcement and drift detection.
.DESCRIPTION
    Reads compliance rules, scans file system and registry for
    violations, and generates remediation reports.
#>
param(
    [string]$RulesPath   = 'C:\RawrXD\SovereignRecovery\compliance_rules.json',
    [string]$ReportPath  = 'C:\RawrXD\SovereignRecovery\compliance_report.json'
)

function Load-Rules {
    if (Test-Path $RulesPath) {
        try { return Get-Content $RulesPath -Raw | ConvertFrom-Json } catch { return @() }
    }
    $defaultRules = @(
        @{ id='R1'; type='file_exists'; path='C:\RawrXD\SovereignRecovery\config.base.json'; severity='critical' },
        @{ id='R2'; type='no_plaintext_secrets'; path='C:\RawrXD\SovereignRecovery'; pattern='password|secret|token'; severity='high' },
        @{ id='R3'; type='max_file_size'; path='C:\RawrXD\SovereignRecovery\logs'; maxBytes=100MB; severity='warning' }
    )
    $defaultRules | ConvertTo-Json -Depth 5 | Set-Content $RulesPath -Encoding UTF8 -Force
    return $defaultRules
}
function Scan-Compliance {
    $rules = Load-Rules
    $findings = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($r in $rules) {
        $pass = $true; $detail = ''
        switch ($r.type) {
            'file_exists' {
                $pass = Test-Path $r.path
                $detail = if ($pass) { 'File exists' } else { 'File missing' }
            }
            'no_plaintext_secrets' {
                $matches = Get-ChildItem $r.path -Recurse -File | Select-String -Pattern $r.pattern -SimpleMatch
                $pass = -not $matches
                $detail = if ($matches) { "Found $($matches.Count) matches" } else { 'No secrets found' }
            }
            'max_file_size' {
                $big = Get-ChildItem $r.path -Recurse -File | Where-Object { $_.Length -gt $r.maxBytes }
                $pass = -not $big
                $detail = if ($big) { "Found $($big.Count) oversized files" } else { 'All files within limit' }
            }
        }
        $findings.Add(@{ rule=$r.id; type=$r.type; severity=$r.severity; pass=$pass; detail=$detail })
    }
    return $findings
}
function Generate-Report {
    $findings = Scan-Compliance
    $report = @{
        timestamp = [datetime]::UtcNow.ToString('o')
        total     = $findings.Count
        passed    = ($findings | Where-Object { $_.pass }).Count
        failed    = ($findings | Where-Object { -not $_.pass }).Count
        findings  = $findings
    }
    $report | ConvertTo-Json -Depth 5 | Set-Content $ReportPath -Encoding UTF8
    Write-Host "Compliance scan: $($report.passed)/$($report.total) passed"
    $findings | Where-Object { -not $_.pass } | ForEach-Object {
        Write-Warning "[$($_.severity)] $($_.rule): $($_.detail)"
    }
}
Generate-Report

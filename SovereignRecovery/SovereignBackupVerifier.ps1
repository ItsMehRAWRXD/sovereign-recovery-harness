# ==============================================================================
# SECTION 41: SOVEREIGN BACKUP VERIFIER - INTEGRITY CHECK & HASH AUDIT
# ==============================================================================
param(
    [string]$BackupDir = "C:\RawrXD\Backups",
    [string]$ReportPath = "C:\RawrXD\backup_integrity_report.json"
)

function Test-BackupIntegrity {
    param([string]$Directory)

    if (-not (Test-Path $Directory)) {
        Write-Host "[VERIFIER] Backup directory not found: $Directory" -ForegroundColor Yellow
        return $null
    }

    $Files = Get-ChildItem -Path $Directory -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue
    if ($Files.Count -eq 0) {
        Write-Host "[VERIFIER] No backup archives found to audit." -ForegroundColor Yellow
        return $null
    }

    Write-Host "[VERIFIER] Auditing $($Files.Count) backup archives for structural integrity..." -ForegroundColor Cyan

    $ValidCount = 0
    $FaultedCount = 0
    $Results = [System.Collections.Generic.List[PSCustomObject]]::new()

    foreach ($File in $Files) {
        $RawContent = Get-Content -Path $File.FullName -Raw -ErrorAction SilentlyContinue
        $Hash = if ($RawContent) { (Get-FileHash -InputStream ([System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes($RawContent))) -Algorithm SHA256).Hash } else { "EMPTY" }
        $Size = $File.Length
        $IsValid = $false

        if ($RawContent -and $Size -gt 0) {
            $Tokens = $null; $Errors = $null
            [System.Management.Automation.Language.Parser]::ParseInput($RawContent, [ref]$Tokens, [ref]$Errors) | Out-Null
            if ($Errors.Count -eq 0) {
                $ValidCount++
                $IsValid = $true
            } else {
                $FaultedCount++
            }
        } else {
            $FaultedCount++
        }

        $Results.Add([PSCustomObject]@{
            FileName = $File.Name
            Size = $Size
            Hash = $Hash
            Valid = $IsValid
            Timestamp = $File.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
        })
    }

    $Report = [PSCustomObject]@{
        AuditTimestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        TotalFiles = $Files.Count
        ValidArchives = $ValidCount
        FaultedArchives = $FaultedCount
        IntegrityRate = if ($Files.Count -gt 0) { [Math]::Round((($ValidCount / $Files.Count) * 100), 2) } else { 0 }
        FileDetails = $Results
    }

    try {
        $Report | ConvertTo-Json -Depth 3 | Out-File -FilePath $ReportPath -Encoding utf8 -Force
        Write-Host "[VERIFIER] Integrity report written to: $ReportPath" -ForegroundColor Green
    } catch {
        Write-Warning "Failed to write integrity report: $_"
    }

    Write-Host "`n==============================================================================" -ForegroundColor DarkGray
    Write-Host "                BACKUP INTEGRITY AUDIT RESULTS" -ForegroundColor Green
    Write-Host "==============================================================================" -ForegroundColor DarkGray
    Write-Host "  Total Archives Audited : $($Report.TotalFiles)"
    Write-Host "  Valid Structured Files : $ValidCount" -ForegroundColor Green
    Write-Host "  Faulted Archives       : $FaultedCount" -ForegroundColor $(if ($FaultedCount -gt 0) { "Red" } else { "Gray" })
    Write-Host "  Integrity Rate         : $($Report.IntegrityRate) %" -ForegroundColor $(if ($Report.IntegrityRate -ge 95) { "Green" } else { "Yellow" })
    Write-Host "==============================================================================" -ForegroundColor DarkGray

    return $Report
}

Test-BackupIntegrity -Directory $BackupDir
Write-Host "`n[INTEGRITY] Running backup archive integrity scan..." -ForegroundColor Cyan

$BackupPath = "C:\RawrXD\Backups"
$SwarmRoot = "C:\RawrXD\SwarmTest"

$TotalFiles = 0
$ValidFiles = 0
$CorruptFiles = 0

if (Test-Path $BackupPath) {
    $Files = Get-ChildItem -Path $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue
    $TotalFiles = $Files.Count
    foreach ($File in $Files) {
        try {
            $Content = Get-Content -Path $File.FullName -Raw -ErrorAction Stop
            $Tokens = $null
            $Errors = $null
            [System.Management.Automation.Language.Parser]::ParseInput($Content, [ref]$Tokens, [ref]$Errors) | Out-Null
            if ($Errors.Count -eq 0) {
                $ValidFiles++
            } else {
                $CorruptFiles++
                Write-Host "  [WARN] Corrupt archive: $($File.Name) ($($Errors.Count) faults)" -ForegroundColor Yellow
            }
        } catch {
            $CorruptFiles++
        }
    }
}

# Also scan swarm backups
if (Test-Path $SwarmRoot) {
    $SwarmBackups = Get-ChildItem -Path $SwarmRoot -Filter "patch_rec_#*.ps1" -Recurse -ErrorAction SilentlyContinue
    foreach ($File in $SwarmBackups) {
        $TotalFiles++
        try {
            $Content = Get-Content -Path $File.FullName -Raw -ErrorAction Stop
            $Tokens = $null
            $Errors = $null
            [System.Management.Automation.Language.Parser]::ParseInput($Content, [ref]$Tokens, [ref]$Errors) | Out-Null
            if ($Errors.Count -eq 0) {
                $ValidFiles++
            } else {
                $CorruptFiles++
            }
        } catch {
            $CorruptFiles++
        }
    }
}

Write-Host "`n==============================================================================" -ForegroundColor DarkGray
Write-Host "                SOVEREIGN BACKUP ARCHIVE INTEGRITY SCAN" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "  Total Archives Scanned : $TotalFiles"
Write-Host "  Valid (AST-clean)       : $ValidFiles" -ForegroundColor Green
Write-Host "  Corrupt (AST-faulted)   : $CorruptFiles" -ForegroundColor $(if ($CorruptFiles -gt 0) { "Yellow" } else { "Gray" })
Write-Host "  Integrity Index         : $(if ($TotalFiles -gt 0) { [Math]::Round((($ValidFiles / $TotalFiles) * 100), 2) } else { 100 })%" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray
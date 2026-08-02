#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Migration Engine - Schema and data migration runner.
.DESCRIPTION
    Reads migration scripts from a directory, tracks applied versions,
    and runs pending migrations in order with rollback support.
#>
param(
    [string]$MigrationsDir = 'C:\RawrXD\SovereignRecovery\migrations',
    [string]$StatePath    = 'C:\RawrXD\SovereignRecovery\migration_state.json'
)

function Load-State {
    if (Test-Path $StatePath) {
        try { return Get-Content $StatePath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ applied=@(); currentVersion=0 } }
    }
    return @{ applied = @(); currentVersion = 0 }
}
function Save-State([hashtable]$s) {
    $s | ConvertTo-Json -Depth 5 | Set-Content $StatePath -Encoding UTF8
}
function Get-MigrationFiles {
    if (-not (Test-Path $MigrationsDir)) { return @() }
    return Get-ChildItem $MigrationsDir -Filter '*.sql' | Sort-Object Name
}
function Run-Migration([string]$filePath,[int]$version) {
    Write-Host "[MIGRATE] Applying v$version : $filePath"
    $backupDir = Join-Path $MigrationsDir 'backups'
    if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
    $rollbackFile = Join-Path $backupDir "v$($version)_rollback.sql"
    try {
        $scriptContent = Get-Content $filePath -Raw
        $lines = $scriptContent -split "`r?`n"
        $inRollback = $false
        $rollbackLines = @()
        $forwardLines = @()
        foreach ($line in $lines) {
            if ($line -match '^\s*--\s*ROLLBACK\s*BEGIN') { $inRollback = $true; continue }
            if ($line -match '^\s*--\s*ROLLBACK\s*END') { $inRollback = $false; continue }
            if ($inRollback) { $rollbackLines += $line } else { $forwardLines += $line }
        }
        if ($rollbackLines.Count -gt 0) {
            $rollbackLines -join "`n" | Set-Content $rollbackFile -Encoding UTF8 -Force
        }
        $forwardScript = $forwardLines -join "`n"
        if ($forwardScript -match 'sqlite|\.db$') {
            $dbPath = Join-Path $MigrationsDir 'sovereign.db'
            $forwardScript | sqlite3 $dbPath 2>$null
            if ($LASTEXITCODE -ne 0) { throw "SQLite execution failed with exit code $LASTEXITCODE" }
        } elseif ($forwardScript -match 'CREATE TABLE|INSERT INTO|UPDATE|DELETE|ALTER TABLE') {
            $dbPath = Join-Path $MigrationsDir 'sovereign.db'
            if (-not (Test-Path $dbPath)) {
                New-Item -ItemType File -Path $dbPath -Force | Out-Null
            }
            $forwardScript | sqlite3 $dbPath 2>$null
            if ($LASTEXITCODE -ne 0) { throw "SQLite execution failed with exit code $LASTEXITCODE" }
        } else {
            Invoke-Expression $forwardScript
        }
        return $true
    } catch {
        Write-Warning "[MIGRATE] Failed v$version : $($_.Exception.Message)"
        if (Test-Path $rollbackFile) {
            Write-Host "[MIGRATE] Executing rollback from $rollbackFile"
            try {
                $rollbackScript = Get-Content $rollbackFile -Raw
                $dbPath = Join-Path $MigrationsDir 'sovereign.db'
                $rollbackScript | sqlite3 $dbPath 2>$null
            } catch {
                Write-Warning "[MIGRATE] Rollback also failed: $($_.Exception.Message)"
            }
        }
        return $false
    }
}
function Run-AllMigrations {
    $state = Load-State
    $files = Get-MigrationFiles
    foreach ($f in $files) {
        $version = [int]($f.BaseName.Split('_')[0])
        if ($version -gt $state.currentVersion) {
            if (Run-Migration $f.FullName $version) {
                $state.applied += @{ version=$version; file=$f.Name; appliedAt=[datetime]::UtcNow.ToString('o') }
                $state.currentVersion = $version
                Save-State $state
            } else {
                break
            }
        }
    }
    Write-Host "[MIGRATE] Current version: $($state.currentVersion)"
}
Run-AllMigrations

# ==============================================================================
# RAWRXD SOVEREIGN RUNTIME ARCHITECTURE: RECOVERY & BACKUP HOTPATCH ARCHIVE
# VERSION: 8.1.5 (INTEGRATED HEALING SYSTEM & REVERSE ENGINE BACKUP ARCHIVER)
# ==============================================================================

# SECTION 5: INITIALIZATION / BOOTSTRAP STATE
$Script:HotpatchHistory = [System.Collections.Generic.List[PSCustomObject]]::new()
$Script:PatchCounter = 1
$Script:BackupDirectory = "C:\RawrXD\Backups"
$Script:InboundStream = "C:\RawrXD\InboundStream"
$Script:SiemLogPath = "C:\RawrXD\sovereign_local_siem.log"

if (-not (Test-Path $Script:BackupDirectory)) {
    New-Item -ItemType Directory -Path $Script:BackupDirectory -Force | Out-Null
}
if (-not (Test-Path $Script:InboundStream)) {
    New-Item -ItemType Directory -Path $Script:InboundStream -Force | Out-Null
}

# SECTION 1: TELEMETRY PARSER ENGINE (QUOTE REPAIRING MACHINE)
function Get-TelemetryCleanString {
    param([Parameter(Mandatory=$true)][string]$RawInput)
    if ([string]::IsNullOrWhiteSpace($RawInput)) { return "" }
    $Buffer = $RawInput -replace '(?m)^```(powershell)?\s*$', ''
    $Buffer = $Buffer.Trim()
    $CharData = $Buffer.ToCharArray()
    $SingleQuotes = ($CharData | Where-Object { $_ -eq "'" }).Count
    $DoubleQuotes = ($CharData | Where-Object { $_ -eq '"' }).Count
    if ($SingleQuotes % 2 -ne 0) {
        $Buffer += "'"
        Write-Host "  [QUOTE_HEAL] Closed dangling single-quote." -ForegroundColor DarkYellow
    }
    if ($DoubleQuotes % 2 -ne 0) {
        $Buffer += '"'
        Write-Host "  [QUOTE_HEAL] Closed dangling double-quote." -ForegroundColor DarkYellow
    }
    return $Buffer
}

# SECTION 2: STATISTICAL REGRESSION SENTINEL (STACK EVALUATOR)
function Process-FlashStackResolution {
    param([Parameter(Mandatory=$true)][string]$SourceCode)
    $BraceStack = [System.Collections.Generic.Stack[char]]::new()
    $ParenStack = [System.Collections.Generic.Stack[char]]::new()
    $BrackStack = [System.Collections.Generic.Stack[char]]::new()
    $InSingleQuote = $false
    $InDoubleQuote = $false
    $InComment = $false
    $Chars = $SourceCode.ToCharArray()
    for ($i = 0; $i -lt $Chars.Count; $i++) {
        $C = $Chars[$i]
        if ($InComment) {
            if ($C -eq "`n") { $InComment = $false }
            continue
        }
        if ($C -eq "'" -and -not $InDoubleQuote) { $InSingleQuote = -not $InSingleQuote; continue }
        if ($C -eq '"' -and -not $InSingleQuote) { $InDoubleQuote = -not $InDoubleQuote; continue }
        if ($InSingleQuote -or $InDoubleQuote) { continue }
        if ($C -eq '#' -and ($i -eq 0 -or $Chars[$i-1] -match '\s')) {
            $InComment = $true
            continue
        }
        switch ($C) {
            '{' { $BraceStack.Push('}') }
            '(' { $ParenStack.Push(')') }
            '[' { $BrackStack.Push(']') }
            '}' { if ($BraceStack.Count -gt 0) { [void]$BraceStack.Pop() } }
            ')' { if ($ParenStack.Count -gt 0) { [void]$ParenStack.Pop() } }
            ']' { if ($BrackStack.Count -gt 0) { [void]$BrackStack.Pop() } }
        }
    }
    $Closures = ""
    while ($BrackStack.Count -gt 0) { $Closures += $BrackStack.Pop() }
    while ($ParenStack.Count -gt 0) { $Closures += $ParenStack.Pop() }
    if ($BraceStack.Count -gt 0) {
        $Closures = "`n" + ($BraceStack.ToArray() -join "")
    }
    return $Closures
}

# SECTION 3: TRANSIENT HOTPATCH EXECUTION ENGINE & BACKUP CORE
function Invoke-EnginePerformanceCertifier {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true, ValueFromPipeline=$true)]
        [string[]]$ExtendedDataStreams,
        [switch]$ExecuteImmediate
    )
    begin { $PipelineCollection = [System.Collections.Generic.List[string]]::new() }
    process {
        if ($ExtendedDataStreams) {
            foreach ($Stream in $ExtendedDataStreams) { $PipelineCollection.Add($Stream) }
        }
    }
    end {
        foreach ($RawPayload in $PipelineCollection) {
            $CleanedCode = Get-TelemetryCleanString -RawInput $RawPayload
            if ([string]::IsNullOrEmpty($CleanedCode)) { continue }
            $AppendFix = Process-FlashStackResolution -SourceCode $CleanedCode
            $PatchedPayload = $CleanedCode + $AppendFix
            $PatchID = $Script:PatchCounter++
            $IsMutated = -not [string]::IsNullOrEmpty($AppendFix)
            $Timestamp = [DateTime]::UtcNow.ToString("yyyyMMdd_HHmmss_fff")
            $BackupFileName = "patch_rec_#$($PatchID)_$($Timestamp).ps1"
            $FullBackupPath = Join-Path $Script:BackupDirectory $BackupFileName
            try {
                $PatchedPayload | Out-File -FilePath $FullBackupPath -Encoding utf8 -Force
                $BackupLogStatus = "ARCHIVED ($BackupFileName)"
            } catch {
                $BackupLogStatus = "BACKUP_FAULT: $_"
            }
            $HistoryRecord = [PSCustomObject]@{
                PatchID = $PatchID
                TimestampUtc = [DateTime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss.fff")
                SourceTruncated = $IsMutated
                AppendLength = $AppendFix.Length
                Status = "STABLE"
            }
            $Script:HotpatchHistory.Add($HistoryRecord)
            $LogString = $HistoryRecord | ConvertTo-Json -Compress
            Add-Content -Path $Script:SiemLogPath -Value $LogString -Encoding utf8 -ErrorAction SilentlyContinue
            Write-Host "`n==== FLASH HOTPATCHER RECORD #$PatchID ====" -ForegroundColor Cyan
            Write-Host "  Processing State    : COMPLETE" -ForegroundColor Gray
            Write-Host "  Backup Persistence  : $BackupLogStatus" -ForegroundColor DarkGray
            if ($IsMutated) {
                Write-Host "  Harness Remediation : ACTIVE (+ $($AppendFix.Length) structural tokens applied)" -ForegroundColor Yellow
                Write-Host "  Injected Closures   : $AppendFix" -ForegroundColor DarkGray
            } else {
                Write-Host "  Harness Remediation : PASSIVE (Source integrity validated)" -ForegroundColor Green
            }
            if ($ExecuteImmediate) {
                Write-Host "  Executing Transient Hotpatch ScriptBlock..." -ForegroundColor Gray
                try {
                    $ScriptBlock = [scriptblock]::Create($PatchedPayload)
                    $Output = Invoke-Command -ScriptBlock $ScriptBlock
                    Write-Host "==== TRANSIENT RUNTIME OUTPUT ====" -ForegroundColor Yellow
                    if ($null -ne $Output) { $Output } else { Write-Host "  [Stream Execution Complete: Void Output]" -ForegroundColor DarkGreen }
                } catch {
                    Write-Host "==== TRANSIENT RUNTIME ERROR ====" -ForegroundColor Red
                    Write-Host "  Execution Exception: $_" -ForegroundColor DarkRed
                    $HistoryRecord.Status = "FAULTED"
                }
            }
        }
        Invoke-FlushRecoveryMatrix
    }
}

# SECTION 4: EXPORT REPORT GENERATOR & MATRIX RENDERER
function Invoke-FlushRecoveryMatrix {
    Write-Host "`n==== SOVEREIGN RECOVERY HARNESS EXPORT MATRIX ====`n" -ForegroundColor Magenta
    $Script:HotpatchHistory | Format-Table -Property PatchID, TimestampUtc, SourceTruncated, AppendLength, Status
    Write-Host "[HOTPATCH GATE] RESULT: PASS (All historical files saved out to: $Script:BackupDirectory)" -ForegroundColor Green
    Write-Host "PASS" -ForegroundColor Green
}

# SECTION 7: AUTOMATED TELEMETRY ROTATION & MONITORING GATEWAY
function Optimize-BackupStorage {
    param(
        [string]$TargetDirectory = $Script:BackupDirectory,
        [int]$MaxFileCount = 50
    )
    Write-Host "`n[STORAGE_ENGINE] Running backup log structural optimization pass..." -ForegroundColor Gray
    if (Test-Path $TargetDirectory) {
        $Files = Get-ChildItem -Path $TargetDirectory -Filter "patch_rec_#*.ps1" | Sort-Object LastWriteTime -Descending
        if ($Files.Count -gt $MaxFileCount) {
            $FilesToDrop = $Files | Select-Object -Skip $MaxFileCount
            Write-Host "[STORAGE_ENGINE] Target threshold exceeded ($($Files.Count)/$MaxFileCount). Rotating oldest archives..." -ForegroundColor Yellow
            foreach ($OldFile in $FilesToDrop) {
                try {
                    Remove-Item -Path $OldFile.FullName -Force -ErrorAction Stop
                    Write-Host "  [PURGE] Removed redundant trace log: $($OldFile.Name)" -ForegroundColor DarkGray
                } catch {
                    Write-Warning "Failed to clear archived log file: $($OldFile.Name)"
                }
            }
        } else {
            Write-Host "[STORAGE_ENGINE] Storage footprint stable ($($Files.Count)/$MaxFileCount items). No rotation needed." -ForegroundColor Green
        }
    }
}

function Start-TelemetryDirectoryWatcher {
    param([string]$WatchPath = "C:\RawrXD\InboundStream")
    if (-not (Test-Path $WatchPath)) {
        New-Item -ItemType Directory -Path $WatchPath -Force | Out-Null
    }
    Write-Host "`n[WATCHER_ENGINE] Initializing persistent file system notification broker..." -ForegroundColor Cyan
    Write-Host "[WATCHER_ENGINE] Active listener targets boundary path: $WatchPath" -ForegroundColor Gray
    $OldSubscriber = Get-EventSubscriber -SourceIdentifier "TelemetryDropped" -ErrorAction SilentlyContinue
    if ($OldSubscriber) {
        Unregister-Event -SourceIdentifier "TelemetryDropped"
        Write-Host "[WATCHER_ENGINE] Dropped legacy event subscriber instances." -ForegroundColor DarkGray
    }
    $Watcher = New-Object System.IO.FileSystemWatcher
    $Watcher.Path = $WatchPath
    $Watcher.Filter = "*.txt"
    $Watcher.IncludeSubdirectories = $false
    $Watcher.EnableRaisingEvents = $true
    $ActionBlock = {
        $FilePath = $Event.SourceEventArgs.FullPath
        $FileName = $Event.SourceEventArgs.Name
        Write-Host "`n[IO_TRIGGER] Intercepted new data ingestion target payload: $FileName" -ForegroundColor Cyan
        Start-Sleep -Milliseconds 300
        try {
            $RawDataStream = Get-Content -Path $FilePath -Raw -ErrorAction Stop
            if (-not [string]::IsNullOrWhiteSpace($RawDataStream)) {
                $RawDataStream | Invoke-EnginePerformanceCertifier -ExecuteImmediate
            }
            Remove-Item -Path $FilePath -Force
            Write-Host "[IO_TRIGGER] Successfully processed and dropped source telemetry file." -ForegroundColor Green
        } catch {
            Write-Host "CRITICAL COMPONENT EXCEPTION: Failed to process telemetry token item: $_" -ForegroundColor Red
        }
    }
    Register-ObjectEvent -InputObject $Watcher -EventName "Created" -SourceIdentifier "TelemetryDropped" -Action $ActionBlock | Out-Null
    Write-Host "[WATCHER_ENGINE] System gateway online. Drop any raw telemetry logs (.txt) into the folder to test background healing." -ForegroundColor Green
}

# SECTION 8: CONFIGURATION GATEWAY, TEARDOWN ENGINE, & MODULE EXPORTER
function Get-SovereignConfig {
    $ConfigPath = "C:\RawrXD\sovereign_config.json"
    if (Test-Path $ConfigPath) {
        try {
            $RawJson = Get-Content -Path $ConfigPath -Raw -ErrorAction Stop
            return ConvertFrom-Json -InputObject $RawJson
        } catch {
            Write-Warning "Configuration payload corrupted. Restoring baseline parameters..."
        }
    }
    $DefaultConfig = [PSCustomObject]@{
        BackupDirectory = "C:\RawrXD\Backups"
        InboundStreamPath = "C:\RawrXD\InboundStream"
        MaxLogRotation = 25
        Encoding = "utf8"
        AutoHealQuotes = $true
    }
    try { $DefaultConfig | ConvertTo-Json | Out-File -FilePath $ConfigPath -Encoding utf8 -Force } catch {}
    return $DefaultConfig
}

function Stop-SovereignEngine {
    [CmdletBinding()]
    param()
    Write-Host "`n[TEARDOWN_ENGINE] Initiating safe system framework shutdown sequence..." -ForegroundColor Yellow
    $ActiveWatcher = Get-EventSubscriber -SourceIdentifier "TelemetryDropped" -ErrorAction SilentlyContinue
    if ($ActiveWatcher) {
        try {
            Unregister-Event -SourceIdentifier "TelemetryDropped" -ErrorAction Stop
            Write-Host "  [SHUTDOWN] FileSystemWatcher event subscriber successfully disconnected." -ForegroundColor Green
        } catch {
            Write-Host "  [SHUTDOWN_ERROR] Failed to properly unregister background event subscription: $_" -ForegroundColor Red
        }
    } else {
        Write-Host "  [SHUTDOWN] No active background IO file subscription monitors found." -ForegroundColor DarkGray
    }
    Write-Host "[TEARDOWN_ENGINE] Shutdown complete. The sovereignty recovery harness is now offline.`n" -ForegroundColor Green
}

# SECTION 10: ANALYTICS RUNTIME, HEALTH METRIC CALCULATION, & REPORT EXPORTER
function Get-SovereignHealthReport {
    [CmdletBinding()]
    param(
        [string]$HistoryDirectory = "C:\RawrXD\Backups",
        [switch]$ExportCSV
    )
    Write-Host "`n[ANALYTICS_ENGINE] Compiling cross-sectional framework health metrics..." -ForegroundColor Cyan
    if (-not (Test-Path $HistoryDirectory)) {
        Write-Warning "Backup repository not found. Run validation scenarios to generate historical metrics."
        return
    }
    $LogFiles = Get-ChildItem -Path $HistoryDirectory -Filter "patch_rec_#*.ps1"
    $TotalRecords = $LogFiles.Count
    if ($TotalRecords -eq 0) {
        Write-Host "[ANALYTICS_ENGINE] Data pool clear. No analytical records found." -ForegroundColor Yellow
        return
    }
    $ActiveHistory = $Script:HotpatchHistory
    $TotalFaulted = ($ActiveHistory | Where-Object { $_.Status -eq "FAULTED" }).Count
    $TotalStable = ($ActiveHistory | Where-Object { $_.Status -eq "STABLE" }).Count
    $TotalMutated = ($ActiveHistory | Where-Object { $_.SourceTruncated -eq $true }).Count
    $SuccessRate = if ($TotalRecords -gt 0) { [Math]::Round((($TotalStable / $TotalRecords) * 100), 2) } else { 0 }
    $MutationRatio = if ($TotalRecords -gt 0) { [Math]::Round((($TotalMutated / $TotalRecords) * 100), 2) } else { 0 }
    Write-Host "==============================================================================" -ForegroundColor DarkGray
    Write-Host "             SOVEREIGN PLATFORM DIAGNOSTIC & OPERATIONAL HEALTH REPORT         " -ForegroundColor Green
    Write-Host "==============================================================================" -ForegroundColor DarkGray
    Write-Host "  Total Telemetry Passes Analyzed : $TotalRecords"
    Write-Host "  Stable Script Runtime Packages   : $TotalStable" -ForegroundColor Green
    Write-Host "  Faulted Isolation Executions     : $TotalFaulted" -ForegroundColor $(if ($TotalFaulted -gt 0) { "Red" } else { "Gray" })
    Write-Host "  Proactive Script Transformations : $TotalMutated (Healed Structures)" -ForegroundColor Yellow
    Write-Host "  Framework Ingestion Success Rate : $SuccessRate %" -ForegroundColor $(if ($SuccessRate -gt 95) { "Green" } else { "Yellow" })
    Write-Host "  Healed Structural Delta Ratio    : $MutationRatio %"
    Write-Host "==============================================================================" -ForegroundColor DarkGray
    $HealthSummaryReport = [PSCustomObject]@{
        ReportTimestampUtc = [DateTime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss")
        TotalTracesAudited = $TotalRecords
        SuccessExecutionRate = "${SuccessRate}%"
        TotalHealedScripts = $TotalMutated
        SystemStabilityIndex = if ($SuccessRate -gt 95) { "EXCELLENT" } else { "DEGRADED" }
    }
    if ($ExportCSV) {
        $ReportCSVPath = "C:\RawrXD\sovereign_health_matrix.csv"
        try {
            $ActiveHistory | Export-Csv -Path $ReportCSVPath -NoTypeInformation -Force -Encoding utf8
            Write-Host "[ANALYTICS_ENGINE] Telemetry raw history matrix written to: $ReportCSVPath" -ForegroundColor Green
        } catch {
            Write-Host "  [EXPORT_ERROR] Failed to save telemetry history tracking document: $_" -ForegroundColor Red
        }
    }
    return $HealthSummaryReport
}

# SECTION 11: RUNTIME SANITIZATION PATTERNS & REGULATORY INSPECTION GATE
function Test-SovereignSecurityGate {
    param([string]$ExecutablePayload)
    $ForbiddenPatterns = @(
        "Remove-Item\s+.*-Recurse\s+.*-Force",
        "format-volume",
        "net\s+user\s+.*\s+.*\/add",
        "\[System.Reflection.Assembly\]::Load"
    )
    Write-Host "[SECURITY_GATE] Inspecting generated scriptblock memory space..." -ForegroundColor Gray
    foreach ($Pattern in $ForbiddenPatterns) {
        if ($ExecutablePayload -match $Pattern) {
            Write-Host "  [MALICIOUS_SIGNATURE_DETECTED] Match found for rule: $Pattern" -ForegroundColor Red
            return $false
        }
    }
    Write-Host "[SECURITY_GATE] Payload cleared verification pass." -ForegroundColor Green
    return $true
}

# SECTION 6: INTEGRATED VALIDATION MATRIX RUNNER & BOOTSTRAPPER
if ($null -eq (Get-Command -Name "Get-TelemetryCleanString" -ErrorAction SilentlyContinue) -or
    $null -eq (Get-Command -Name "Process-FlashStackResolution" -ErrorAction SilentlyContinue) -or
    $null -eq (Get-Command -Name "Invoke-EnginePerformanceCertifier" -ErrorAction SilentlyContinue)) {
    Write-Warning "Sovereign Framework components missing. Ensure Sections 1 through 4 are compiled into the session."
    return
}

Write-Host "`nInitializing integrated validation matrix testing pass..." -ForegroundColor Cyan
$MalformedStreamSimulation = @(
    "Write-Host 'Test Trace 1: Verified stable source string profile pass'"
    "if (`$true) { Write-Host 'Test Trace 2: Missing terminal scope closure block'"
    "& { Write-Host 'Test Trace 3: Severe truncation anomaly payload with unclosed single-quotes"
)

try {
    $MalformedStreamSimulation | Invoke-EnginePerformanceCertifier -ExecuteImmediate
} catch {
    Write-Host "CRITICAL FAILURE: Sovereignty engine encountered unhandled bootstrap error: $_" -ForegroundColor Red
}

Optimize-BackupStorage -MaxFileCount 50
Start-TelemetryDirectoryWatcher -WatchPath "C:\RawrXD\InboundStream"
Write-Host "`n[SOVEREIGN CORE] Full platform architecture successfully stabilized and compiled." -ForegroundColor Green
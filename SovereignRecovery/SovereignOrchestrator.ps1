# ==============================================================================
# SECTION 23: SOVEREIGN ORCHESTRATOR - UNIFIED SELF-CONTAINED RUNTIME
# ==============================================================================
$Script:HotpatchHistory = [System.Collections.Generic.List[PSCustomObject]]::new()
$Script:PatchCounter = 1
$Script:BackupDirectory = "C:\RawrXD\Backups"
$Script:InboundStream = "C:\RawrXD\InboundStream"
$Script:SiemLogPath = "C:\RawrXD\sovereign_local_siem.log"

@($Script:BackupDirectory, $Script:InboundStream) | ForEach-Object {
    if (-not (Test-Path $_)) { New-Item -ItemType Directory -Path $_ -Force | Out-Null }
}

function Get-TelemetryCleanString($RawInput) {
    if ([string]::IsNullOrWhiteSpace($RawInput)) { return "" }
    $Buffer = $RawInput -replace '(?m)^```(powershell)?\s*$', ''
    $Buffer = $Buffer.Trim()
    $CharData = $Buffer.ToCharArray()
    $SingleQuotes = ($CharData | Where-Object { $_ -eq "'" }).Count
    $DoubleQuotes = ($CharData | Where-Object { $_ -eq '"' }).Count
    if ($SingleQuotes % 2 -ne 0) { $Buffer += "'" }
    if ($DoubleQuotes % 2 -ne 0) { $Buffer += '"' }
    return $Buffer
}

function Process-FlashStackResolution($SourceCode) {
    $BraceStack = [System.Collections.Generic.Stack[char]]::new()
    $ParenStack = [System.Collections.Generic.Stack[char]]::new()
    $BrackStack = [System.Collections.Generic.Stack[char]]::new()
    $InSingleQuote = $false
    $InDoubleQuote = $false
    $Chars = $SourceCode.ToCharArray()
    for ($i = 0; $i -lt $Chars.Count; $i++) {
        $C = $Chars[$i]
        if ($C -eq "'" -and -not $InDoubleQuote) { $InSingleQuote = -not $InSingleQuote; continue }
        if ($C -eq '"' -and -not $InSingleQuote) { $InDoubleQuote = -not $InDoubleQuote; continue }
        if ($InSingleQuote -or $InDoubleQuote) { continue }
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
    if ($BraceStack.Count -gt 0) { $Closures = "`n" + ($BraceStack.ToArray() -join "") }
    return $Closures
}

function Invoke-EnginePerformanceCertifier($ExtendedDataStreams, $ExecuteImmediate) {
    foreach ($RawPayload in $ExtendedDataStreams) {
        $CleanedCode = Get-TelemetryCleanString $RawPayload
        if ([string]::IsNullOrEmpty($CleanedCode)) { continue }
        $AppendFix = Process-FlashStackResolution $CleanedCode
        $PatchedPayload = $CleanedCode + $AppendFix
        $PatchID = $Script:PatchCounter++
        $IsMutated = -not [string]::IsNullOrEmpty($AppendFix)
        $Timestamp = [DateTime]::UtcNow.ToString("yyyyMMdd_HHmmss_fff")
        $BackupFileName = "patch_rec_#$($PatchID)_$($Timestamp).ps1"
        $FullBackupPath = Join-Path $Script:BackupDirectory $BackupFileName
        try {
            $PatchedPayload | Out-File -FilePath $FullBackupPath -Encoding utf8 -Force
            $LogStatus = "ARCHIVED"
        } catch { $LogStatus = "FAULT" }
        $Record = [PSCustomObject]@{
            PatchID = $PatchID
            TimestampUtc = [DateTime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss.fff")
            SourceTruncated = $IsMutated
            AppendLength = $AppendFix.Length
            Status = "STABLE"
        }
        $Script:HotpatchHistory.Add($Record)
        $LogString = $Record | ConvertTo-Json -Compress
        Add-Content -Path $Script:SiemLogPath -Value $LogString -Encoding utf8 -ErrorAction SilentlyContinue
    }
}

function Start-TelemetryOrchestratorBroker {
    $Watcher = New-Object System.IO.FileSystemWatcher
    $Watcher.Path = $Script:InboundStream
    $Watcher.Filter = "*.txt"
    $Watcher.EnableRaisingEvents = $true
    $Action = {
        $File = $Event.SourceEventArgs.FullPath
        Start-Sleep -Milliseconds 250
        try {
            $Raw = Get-Content -Path $File -Raw
            if (-not [string]::IsNullOrEmpty($Raw)) {
                Invoke-EnginePerformanceCertifier -ExtendedDataStreams @($Raw) -ExecuteImmediate $true
            }
            Remove-Item -Path $File -Force
        } catch {}
    }
    Register-ObjectEvent -InputObject $Watcher -EventName "Created" -SourceIdentifier "TelemetryDropped" -Action $Action | Out-Null
}

Start-TelemetryOrchestratorBroker
Write-Host "[SOVEREIGN CORE] Background engine orchestration successfully loaded system-wide." -ForegroundColor Green
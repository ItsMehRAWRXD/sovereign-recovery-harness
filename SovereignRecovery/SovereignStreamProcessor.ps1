# ==============================================================================
# SECTION 43: SOVEREIGN TELEMETRY STREAM PROCESSOR - PIPELINE WORKER
# ==============================================================================
$Script:PatchCounter = 0
$Script:BackupDirectory = "C:\RawrXD\SovereignRecovery\Backups"
if (-not (Test-Path $Script:BackupDirectory)) {
    New-Item -ItemType Directory -Path $Script:BackupDirectory -Force | Out-Null
}

function Get-TelemetryCleanString {
    param([string]$RawInput)
    if ([string]::IsNullOrWhiteSpace($RawInput)) { return $null }
    $Cleaned = $RawInput -replace "`r`n", "`n" -replace "^\s+|\s+$", "" -replace "[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]", ""
    if ($Cleaned -match '^\s*\{|^\s*\[') {
        try { $null = $Cleaned | ConvertFrom-Json; return $Cleaned } catch { return $Cleaned }
    }
    if ($Cleaned -match '^(function|class|param|#Requires)\s') { return $Cleaned }
    return $Cleaned
}

function Process-FlashStackResolution {
    param([string]$SourceCode)
    if ([string]::IsNullOrWhiteSpace($SourceCode)) { return "" }
    $Missing = @()
    $OpenBraces = ($SourceCode -split '\{' ).Count - ($SourceCode -split '\}' ).Count
    $OpenParens = ($SourceCode -split '\(' ).Count - ($SourceCode -split '\)' ).Count
    $OpenBrackets = ($SourceCode -split '\[' ).Count - ($SourceCode -split '\]' ).Count
    if ($OpenBraces -gt 0) { $Missing += "`n" + ("}" * $OpenBraces) }
    if ($OpenParens -gt 0) { $Missing += "`n" + (")" * $OpenParens) }
    if ($OpenBrackets -gt 0) { $Missing += "`n" + ("]" * $OpenBrackets) }
    if ($SourceCode -notmatch '"\s*$') { $Missing += "`n" }
    return $Missing -join ""
}

function Invoke-TelemetryStream {
    param(
        [Parameter(Mandatory=$true, ValueFromPipeline=$true)]
        [string]$Payload,
        [switch]$Validate,
        [switch]$Archive
    )

    begin {
        $StreamCount = 0
        $ValidCount = 0
        $HealedCount = 0
    }

    process {
        $StreamCount++
        $Cleaned = Get-TelemetryCleanString -RawInput $Payload

        if ([string]::IsNullOrEmpty($Cleaned)) { return }

        if ($Validate) {
            $Tokens = $null; $Errors = $null
            [System.Management.Automation.Language.Parser]::ParseInput($Cleaned, [ref]$Tokens, [ref]$Errors) | Out-Null
            if ($Errors.Count -eq 0) { $ValidCount++ }
        }

        $Closures = Process-FlashStackResolution -SourceCode $Cleaned
        $Patched = $Cleaned + $Closures

        if (-not [string]::IsNullOrEmpty($Closures)) { $HealedCount++ }

        if ($Archive) {
            $Timestamp = [DateTime]::UtcNow.ToString("yyyyMMdd_HHmmss_fff")
            $PatchID = $Script:PatchCounter++
            $FileName = "patch_rec_#$PatchID`_$Timestamp.ps1"
            $FilePath = Join-Path $Script:BackupDirectory $FileName
            try {
                $Patched | Out-File -FilePath $FilePath -Encoding utf8 -Force
            } catch {
                Write-Warning "Archive failed for stream #$StreamCount"
            }
        }

        Write-Output $Patched
    }

    end {
        Write-Host "`n[STREAM_PROCESSOR] Processed $StreamCount streams | Valid: $ValidCount | Healed: $HealedCount" -ForegroundColor Cyan
    }
}

function Start-ContinuousStreamProcessor {
    param(
        [string]$WatchPath = "C:\RawrXD\InboundStream",
        [int]$BatchSize = 50,
        [int]$PollIntervalMs = 500
    )

    Write-Host "[STREAM_PROCESSOR] Continuous mode active on $WatchPath (batch: $BatchSize, poll: ${PollIntervalMs}ms)" -ForegroundColor Cyan

    while ($true) {
        $Files = Get-ChildItem -Path $WatchPath -Filter "*.txt" -ErrorAction SilentlyContinue | Select-Object -First $BatchSize
        if ($Files.Count -eq 0) {
            Start-Sleep -Milliseconds $PollIntervalMs
            continue
        }

        foreach ($File in $Files) {
            try {
                $Raw = Get-Content -Path $File.FullName -Raw
                if ($Raw) {
                    $Raw | Invoke-TelemetryStream -Validate -Archive
                }
                Remove-Item -Path $File.FullName -Force -ErrorAction SilentlyContinue
            } catch {}
        }
    }
}
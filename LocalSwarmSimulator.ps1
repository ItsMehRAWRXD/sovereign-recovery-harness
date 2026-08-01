param(
    [string[]]$Nodes = @("NODE-01", "NODE-02", "NODE-03"),
    [string]$BaseDir = "C:\RawrXD\SwarmTest"
)

$ErrorActionPreference = "SilentlyContinue"

function Get-TelemetryCleanString {
    param([string]$In)
    if ([string]::IsNullOrWhiteSpace($In)) { return "" }
    $buf = $In -replace '(?m)^```(powershell)?\s*$', ''
    $buf = $buf.Trim()
    $chars = $buf.ToCharArray()
    $sq = ($chars | Where-Object { $_ -eq "'" }).Count
    $dq = ($chars | Where-Object { $_ -eq '"' }).Count
    if ($sq % 2 -ne 0) { $buf += "'" }
    if ($dq % 2 -ne 0) { $buf += '"' }
    return $buf
}

function Process-FlashStackResolution {
    param([string]$Code)
    $bs = New-Object System.Collections.Generic.Stack[char]
    $ps = New-Object System.Collections.Generic.Stack[char]
    $br = New-Object System.Collections.Generic.Stack[char]
    $inS = $false; $inD = $false
    foreach ($c in $Code.ToCharArray()) {
        if ($c -eq "'" -and -not $inD) { $inS = -not $inS; continue }
        if ($c -eq '"' -and -not $inS) { $inD = -not $inD; continue }
        if ($inS -or $inD) { continue }
        switch ($c) {
            '{' { $bs.Push('}') }
            '(' { $ps.Push(')') }
            '[' { $br.Push(']') }
            '}' { if ($bs.Count -gt 0) { [void]$bs.Pop() } }
            ')' { if ($ps.Count -gt 0) { [void]$ps.Pop() } }
            ']' { if ($br.Count -gt 0) { [void]$br.Pop() } }
        }
    }
    $closures = ""
    while ($br.Count -gt 0) { $closures += $br.Pop() }
    while ($ps.Count -gt 0) { $closures += $ps.Pop() }
    if ($bs.Count -gt 0) { $closures = "`n" + ($bs.ToArray() -join "") }
    return $closures
}

foreach ($Node in $Nodes) {
    $NodeRoot = Join-Path $BaseDir $Node
    $Inbound  = Join-Path $NodeRoot "InboundStream"
    $Backups  = Join-Path $NodeRoot "Backups"
    $Harness  = Join-Path $NodeRoot "harness.ps1"

    foreach ($Folder in @($NodeRoot, $Inbound, $Backups)) {
        if (!(Test-Path $Folder)) { New-Item -ItemType Directory -Path $Folder -Force | Out-Null }
    }

    $EscInbound = $Inbound -replace '\\', '\\'
    $EscBackups = $Backups -replace '\\', '\\'
    $EscRoot    = $NodeRoot -replace '\\', '\\'

    $Body = @(
        "function Get-TelemetryCleanString { param(`$In) if ([string]::IsNullOrWhiteSpace(`$In)) { return '''' }; return `$In.Trim() }"
        "function Process-FlashStackResolution { param(`$Code) `$S = [System.Collections.Generic.Stack[char]]::new(); `$P = [System.Collections.Generic.Stack[char]]::new(); `$B = [System.Collections.Generic.Stack[char]]::new(); `$inS = `$false; `$inD = `$false; foreach (`$c in `$Code.ToCharArray()) { if (`$c -eq '''' -and -not `$inD) { `$inS = -not `$inS; continue }; if (`$c -eq '""' -and -not `$inS) { `$inD = -not `$inD; continue }; if (`$inS -or `$inD) { continue }; if (`$c -eq '{') { `$S.Push('}') }; if (`$c -eq '}') { if (`$S.Count -gt 0) { [void]`$S.Pop() } }; if (`$c -eq '(') { `$P.Push(')') }; if (`$c -eq ')') { if (`$P.Count -gt 0) { [void]`$P.Pop() } }; if (`$c -eq '[') { `$B.Push(']') }; if (`$c -eq ']') { if (`$B.Count -gt 0) { [void]`$B.Pop() } } }; `$cl = ''; while (`$B.Count -gt 0) { `$cl += `$B.Pop() }; while (`$P.Count -gt 0) { `$cl += `$P.Pop() }; if (`$S.Count -gt 0) { `$cl = ""``n"" + (`$S.ToArray() -join '') }; return `$cl }"
        "`$Watcher = New-Object System.IO.FileSystemWatcher"
        "`$Watcher.Path = '$EscInbound'"
        "`$Watcher.Filter = '*.txt'"
        "`$Watcher.EnableRaisingEvents = `$true"
        "`$Action = {"
        "    `$F = `$Event.SourceEventArgs.FullPath"
        "    `$NodeDir = Split-Path (Split-Path `$F -Parent) -Parent"
        "    `$Raw = ''; `$Retries = 0"
        "    while (`$Retries -lt 5) {"
        "        try { `$Raw = [System.IO.File]::ReadAllText(`$F); if (`$Raw) { break } } catch { `$Retries++; Start-Sleep -Milliseconds (100 * `$Retries) }"
        "    }"
        "    if (`$Raw) {"
        "        `$Clean = Get-TelemetryCleanString `$Raw"
        "        `$Fix = Process-FlashStackResolution `$Clean"
        "        `$Save = 'patch_rec_#' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '.ps1'"
        "        (`$Clean + `$Fix) | Out-File -FilePath (Join-Path `$NodeDir 'Backups\`$Save') -Encoding utf8 -Force"
        "        `$Rec = [PSCustomObject]@{ Node = (Split-Path `$NodeDir -Leaf); SourceTruncated = (`$Fix.Length -gt 0); Status = 'STABLE' }"
        "        `$Rec | Export-Csv -Path (Join-Path `$NodeDir 'sovereign_health_matrix.csv') -Append -NoTypeInformation"
        "    }"
        "    try { Remove-Item -Path `$F -Force -ErrorAction SilentlyContinue } catch {}"
        "}"
        "`$EventID = 'Telemetry_' + '$Node'"
        "if (Get-EventSubscriber -SourceIdentifier `$EventID -ErrorAction SilentlyContinue) { Unregister-Event -SourceIdentifier `$EventID }"
        "Register-ObjectEvent -InputObject `$Watcher -EventName 'Created' -SourceIdentifier `$EventID -Action `$Action | Out-Null"
        "while (`$true) { Start-Sleep -Seconds 1 }"
    ) -join "`r`n"

    $Body | Out-File -FilePath $Harness -Encoding utf8 -Force
    Start-Process -FilePath "pwsh.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$Harness`"" -WindowStyle Hidden
    Write-Host "[LOCAL_SWARM] $Node engine online (watching: $Inbound)" -ForegroundColor Green
}

Write-Host "`n[LOCAL_SWARM] Grid online. Self-contained background runspaces active." -ForegroundColor Cyan
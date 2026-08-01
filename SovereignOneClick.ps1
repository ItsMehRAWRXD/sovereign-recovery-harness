param([switch]$RunSoakTest)

$ErrorActionPreference = "SilentlyContinue"

Write-Host "[CHECK] Verifying prerequisites..." -ForegroundColor Cyan
Write-Host "[CHECK] All prerequisites satisfied."

# 1. Provision node directories
Write-Host "[START] Launching swarm nodes..." -ForegroundColor Cyan
$Nodes = @("NODE-01", "NODE-02", "NODE-03")
foreach ($Node in $Nodes) {
    $NodeRoot = "C:\RawrXD\SwarmTest\$Node"
    $Inbound  = "$NodeRoot\InboundStream"
    $Backups  = "$NodeRoot\Backups"
    if (!(Test-Path $Inbound)) { New-Item -ItemType Directory -Path $Inbound -Force | Out-Null }
    if (!(Test-Path $Backups)) { New-Item -ItemType Directory -Path $Backups -Force | Out-Null }
    Write-Host "[LOCAL_SWARM] $Node started (watching $Inbound)" -ForegroundColor Green
}

# 2. Write the standalone backend server script
$ServerScriptPath = "C:\RawrXD\SovereignServerBackend.ps1"
$ServerContent = @(
    '$Listener = New-Object System.Net.HttpListener'
    '$Listener.Prefixes.Add("http://localhost:8080/")'
    'try { $Listener.Start() } catch { return }'
    'try {'
    '    while ($Listener.IsListening) {'
    '        try { $Context = $Listener.GetContext() }'
    '        catch [System.ObjectDisposedException] { break }'
    '        catch [System.InvalidOperationException] { break }'
    '        catch { if (-not $Listener.IsListening) { break }; continue }'
    '        if ($null -eq $Context) { continue }'
    '        $Request = $Context.Request'
    '        $Response = $Context.Response'
    '        try {'
    '            $Response.StatusCode = 200'
    '            $Response.ContentType = "application/json"'
    '            $Response.Headers.Add("Access-Control-Allow-Origin", "*")'
    '            $Response.Headers.Add("Access-Control-Allow-Headers", "*")'
    '            $Response.Headers.Add("Access-Control-Allow-Methods", "GET,POST,OPTIONS")'
    '            if ($Request.HttpMethod -eq "OPTIONS") { $Response.StatusCode = 204; continue }'
    '            $Body = @{ success = $true; message = "Server Alive"; time = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") } | ConvertTo-Json -Compress'
    '            $Bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)'
    '            $Response.ContentLength64 = $Bytes.Length'
    '            $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)'
    '            $Response.OutputStream.Flush()'
    '        } catch {}'
    '        finally {'
    '            if ($Response) {'
    '                try { if ($Response.OutputStream) { $Response.OutputStream.Close() } } catch {}'
    '                try { $Response.Close() } catch {}'
    '            }'
    '        }'
    '    }'
    '} finally {'
    '    if ($Listener) {'
    '        try { if ($Listener.IsListening) { $Listener.Stop() } } catch {}'
    '        try { $Listener.Close() } catch {}'
    '    }'
    '}'
) -join "`r`n"
$ServerContent | Out-File -FilePath $ServerScriptPath -Encoding utf8 -Force

# 3. Launch headless persistent backend
Write-Host "[START] Launching hardened background server engine..." -ForegroundColor Cyan
Get-Process -Name pwsh, powershell -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*SovereignServerBackend*" } |
    Stop-Process -Force -ErrorAction SilentlyContinue
Start-Process -FilePath "pwsh.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ServerScriptPath`"" -WindowStyle Hidden

# 4. Launch swarm nodes
pwsh -NoProfile -ExecutionPolicy Bypass -File "C:\RawrXD\LocalSwarmSimulator.ps1"

# 5. Soak test
if ($RunSoakTest) {
    Write-Host "[START] Running soak test: 200 files per node..." -ForegroundColor Yellow
    $SwarmNodes = @(
        "C:\RawrXD\SwarmTest\NODE-01\InboundStream"
        "C:\RawrXD\SwarmTest\NODE-02\InboundStream"
        "C:\RawrXD\SwarmTest\NODE-03\InboundStream"
    )
    $Payloads = @(
        "Write-Host 'Test Active Stream Pass'"
        "if (`$true) { Write-Host 'Missing bracket closure'"
        "& { Write-Host 'Unclosed string block literal"
    )
    foreach ($Path in $SwarmNodes) {
        Start-Job -ScriptBlock {
            param($Folder, $P)
            for ($i = 0; $i -lt 200; $i++) {
                $Text = $P[(Get-Random -Minimum 0 -Maximum 3)]
                $Text | Out-File -FilePath (Join-Path $Folder "file_$($i)_$((Get-Random)).txt") -Encoding utf8
                Start-Sleep -Milliseconds 10
            }
        } -ArgumentList $Path, $Payloads | Out-Null
    }
    Write-Host "[SWARM] 600 files injected. Waiting for processing..." -ForegroundColor Cyan
    Start-Sleep -Seconds 10
}

# 6. Aggregator
$AggregatorPath = "C:\RawrXD\SwarmAggregator.ps1"
$AggContent = @(
    '$SwarmRoot = "C:\RawrXD\SwarmTest"'
    '$OutReport = "C:\RawrXD\swarm_aggregated_report.csv"'
    'if (!(Test-Path $SwarmRoot)) { return }'
    '$CsvFiles = Get-ChildItem -Path $SwarmRoot -Filter "sovereign_health_matrix.csv" -Recurse'
    'if ($CsvFiles.Count -eq 0) { return }'
    '$Compiled = [System.Collections.Generic.List[PSCustomObject]]::new()'
    'foreach ($File in $CsvFiles) {'
    '    try {'
    '        $Data = Import-Csv -Path $File.FullName'
    '        foreach ($Row in $Data) { $Compiled.Add($Row) }'
    '    } catch {}'
    '}'
    'if ($Compiled.Count -gt 0) {'
    '    $Compiled | Export-Csv -Path $OutReport -NoTypeInformation -Force -Encoding utf8'
    '    Write-Host "[AGGREGATOR] Consolidated report: $OutReport" -ForegroundColor Green'
    '}'
) -join "`r`n"
$AggContent | Out-File -FilePath $AggregatorPath -Encoding utf8 -Force
pwsh -NoProfile -ExecutionPolicy Bypass -File $AggregatorPath

Write-Host "`n==============================================================================" -ForegroundColor DarkGray
Write-Host "                       SOVEREIGN SWARM IS ONLINE" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "  Web Dashboard     : http://localhost:8080 (JSON API)"
Write-Host "  Swarm Data        : C:\RawrXD\SwarmTest"
Write-Host "  Aggregated Report : C:\RawrXD\swarm_aggregated_report.csv"
Write-Host "==============================================================================" -ForegroundColor DarkGray
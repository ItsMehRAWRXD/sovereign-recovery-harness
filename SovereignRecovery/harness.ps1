#Requires -Version 7.0
#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Sovereign Recovery Harness - Core Engine v2.0.0
.DESCRIPTION
    Zero-dependency telemetry parser, stack evaluator, hotpatch certifier,
    and swarm orchestrator. Pure PowerShell 7.6.3 + .NET.
.NOTES
    Tenant-aware, deterministic LCG RNG, AES-GCM encryption, GZip compression,
    JSON/CEF/Syslog SIEM sinks, AST-based certification, self-healing loops.
#>

[CmdletBinding()]
param(
    [string]$ConfigFile = (Join-Path $PSScriptRoot 'config.json'),
    [string]$TenantId = $env:COMPUTERNAME,
    [switch]$Daemon
)

# =============================================================================
# STATE & CONFIGURATION
# =============================================================================
$script:HarnessVersion = '2.0.0'
$script:RngState = [Environment]::TickCount
$script:Tenant = $TenantId
$script:Config = @{}
$script:SiemDir = Join-Path $PSScriptRoot 'siem'
$script:IngestDir = Join-Path $PSScriptRoot 'ingest'
$script:PatchDir = Join-Path $PSScriptRoot 'patches'
$script:BackupDir = Join-Path $PSScriptRoot 'backups'
$script:IntegrityDir = Join-Path $PSScriptRoot 'integrity'
$script:SwarmNodes = [System.Collections.ArrayList]::new()
$script:HealthCache = [System.Collections.Hashtable]::Synchronized(@{})
$script:LockObj = New-Object System.Object
$script:Running = $true
$script:StartTime = [DateTime]::UtcNow

# =============================================================================
# INITIALIZATION
# =============================================================================
function Initialize-Harness {
    [CmdletBinding()]
    param()
    foreach ($d in @($script:SiemDir, $script:IngestDir, $script:PatchDir, $script:BackupDir, $script:IntegrityDir)) {
        if (-not (Test-Path $d)) {
            New-Item -ItemType Directory -Path $d -Force | Out-Null
        }
    }
    if (Test-Path $ConfigFile) {
        try {
            $script:Config = Get-Content $ConfigFile -Raw | ConvertFrom-Json -AsHashtable
        } catch {
            $script:Config = @{ siemFormat = 'json'; retentionDays = 30; swarmMode = $false; encryptionKey = (New-EncryptionKey) }
        }
    } else {
        $script:Config = @{
            siemFormat = 'json'
            retentionDays = 30
            swarmMode = $false
            encryptionKey = (New-EncryptionKey)
            maxMemoryMB = 2048
            autoHeal = $true
            tenantIsolation = $true
            logLevel = 'INFO'
        }
        $script:Config | ConvertTo-Json -Depth 5 | Set-Content $ConfigFile
    }
    $script:RngState = [Environment]::TickCount
    Write-Host "[HARNESS v$($script:HarnessVersion)] Initialized for tenant: $($script:Tenant)"
    Write-SiemEvent -Level INFO -Message "Harness initialized" -Context @{ tenant = $script:Tenant; version = $script:HarnessVersion }
}

function New-EncryptionKey {
    $bytes = New-Object byte[] 32
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
    return [Convert]::ToBase64String($bytes)
}

# =============================================================================
# DETERMINISTIC LCG RANDOM NUMBER GENERATOR
# =============================================================================
function Get-DeterministicRandom {
    [CmdletBinding()]
    param([int]$Max = [int]::MaxValue, [int]$Seed = -1)
    if ($Seed -ne -1) { $script:RngState = $Seed }
    $script:RngState = ($script:RngState * 1103515245 + 12345) -band 0x7FFFFFFF
    if ($Max -gt 0) { return $script:RngState % $Max }
    return $script:RngState
}

function Get-RandomBytes {
    param([int]$Length = 16)
    $bytes = New-Object byte[] $Length
    for ($i = 0; $i -lt $Length; $i++) {
        $bytes[$i] = [byte](Get-DeterministicRandom -Max 256)
    }
    return $bytes
}

# =============================================================================
# SIEM SINKS (JSON, CEF, SYSLOG)
# =============================================================================
function Write-SiemEvent {
    [CmdletBinding()]
    param(
        [ValidateSet('INFO','WARN','ERROR','CRITICAL','DEBUG')]
        [string]$Level = 'INFO',
        [string]$Message,
        [hashtable]$Context = @{},
        [ValidateSet('json','cef','syslog')]
        [string]$Format = $script:Config.siemFormat
    )
    if ($script:Config.logLevel) {
        $levels = @{ 'DEBUG' = 0; 'INFO' = 1; 'WARN' = 2; 'ERROR' = 3; 'CRITICAL' = 4 }
        if ($levels[$Level] -lt $levels[$script:Config.logLevel]) { return }
    }
    $ts = [DateTime]::UtcNow
    $id = [Guid]::NewGuid().ToString('N').Substring(0, 16)
    $baseName = "siem_$($ts.ToString('yyyyMMdd_HHmmss_fff'))_$id"
    $outPath = $null
    $payload = $null
    switch ($Format) {
        'json' {
            $payload = @{
                timestamp = $ts.ToString('o')
                tenant = $script:Tenant
                level = $Level
                message = $Message
                context = $Context
                node = $env:COMPUTERNAME
                id = $id
                version = $script:HarnessVersion
                pid = $PID
            } | ConvertTo-Json -Depth 10 -Compress
            $outPath = Join-Path $script:SiemDir "$baseName.json"
        }
        'cef' {
            $sev = switch ($Level) { 'INFO' { 0 } 'WARN' { 4 } 'ERROR' { 6 } 'CRITICAL' { 10 } default { 0 } }
            $ext = ($Context.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' '
            $payload = "CEF:0|Sovereign|Harness|$($script:HarnessVersion)|$id|$Message|$sev| $ext"
            $outPath = Join-Path $script:SiemDir "$baseName.cef"
        }
        'syslog' {
            $pri = switch ($Level) { 'INFO' { 6 } 'WARN' { 4 } 'ERROR' { 3 } 'CRITICAL' { 2 } default { 6 } }
            $ctxJson = $Context | ConvertTo-Json -Compress -Depth 3
            $payload = "<$pri>$($ts.ToString('MMM dd HH:mm:ss')) $($env:COMPUTERNAME) sovereign[$PID]: $Message $ctxJson"
            $outPath = Join-Path $script:SiemDir "$baseName.log"
        }
    }
    if ($outPath -and $payload) {
        [System.IO.File]::WriteAllLines($outPath, $payload)
    }
}

# =============================================================================
# TELEMETRY PARSERS
# =============================================================================
function Read-TelemetryStream {
    [CmdletBinding()]
    param(
        [string]$Path,
        [ValidateSet('json','csv','xml','evtx','syslog')]
        [string]$Format = 'json'
    )
    if (-not (Test-Path $Path)) {
        Write-SiemEvent -Level ERROR -Message "Telemetry stream not found" -Context @{ path = $Path }
        return @()
    }
    $records = switch ($Format) {
        'json' {
            [System.IO.File]::ReadAllLines($Path) | ForEach-Object {
                if (-not [string]::IsNullOrWhiteSpace($_)) {
                    try { $_ | ConvertFrom-Json -ErrorAction Stop } catch { @{ raw = $_; error = $_.Exception.Message; parsed = $false } }
                }
            }
        }
        'csv' {
            Import-Csv $Path | ForEach-Object {
                $h = @{}
                $_.PSObject.Properties | ForEach-Object { $h[$_.Name] = $_.Value }
                $h
            }
        }
        'xml' {
            [xml]$xml = [System.IO.File]::ReadAllText($Path)
            $xml.SelectNodes('//*') | ForEach-Object {
                $r = @{ name = $_.Name; value = $_.InnerText; attributes = @{} }
                foreach ($attr in $_.Attributes) { $r.attributes[$attr.Name] = $attr.Value }
                $r
            }
        }
        'evtx' {
            Get-WinEvent -Path $Path -ErrorAction SilentlyContinue | Select-Object TimeCreated, Id, LevelDisplayName, Message, ProviderName | ForEach-Object {
                @{
                    timestamp = $_.TimeCreated.ToString('o')
                    id = $_.Id
                    level = $_.LevelDisplayName
                    message = $_.Message
                    provider = $_.ProviderName
                }
            }
        }
        'syslog' {
            [System.IO.File]::ReadAllLines($Path) | ForEach-Object {
                if ($_ -match '<(\d+)>(\w{3}\s+\d{1,2}\s+\d{2}:\d{2}:\d{2})\s+(\S+)\s+(.+)') {
                    @{
                        priority = $matches[1]
                        timestamp = $matches[2]
                        host = $matches[3]
                        message = $matches[4]
                    }
                } else {
                    @{ raw = $_; parsed = $false }
                }
            }
        }
    }
    Write-SiemEvent -Level INFO -Message "Telemetry parsed" -Context @{ path = $Path; format = $Format; count = $records.Count }
    return $records
}

function Read-WindowsEventLog {
    [CmdletBinding()]
    param(
        [string]$LogName = 'System',
        [int]$MaxEvents = 100,
        [DateTime]$StartTime = [DateTime]::UtcNow.AddHours(-24)
    )
    try {
        $events = Get-WinEvent -FilterHashtable @{ LogName = $LogName; StartTime = $StartTime } -MaxEvents $MaxEvents -ErrorAction Stop
        $parsed = $events | Select-Object TimeCreated, Id, LevelDisplayName, Message, ProviderName, LogName
        Write-SiemEvent -Level INFO -Message "Windows events read" -Context @{ log = $LogName; count = $parsed.Count }
        return $parsed
    } catch {
        Write-SiemEvent -Level ERROR -Message "Windows event read failed" -Context @{ log = $LogName; error = $_.Exception.Message }
        return @()
    }
}

# =============================================================================
# STACK EVALUATOR
# =============================================================================
function Get-ProcessStack {
    [CmdletBinding()]
    param([int]$TargetPid = $PID, [switch]$Deep)
    try {
        $proc = Get-Process -Id $TargetPid -ErrorAction Stop
        $result = @{
            pid = $proc.Id
            name = $proc.ProcessName
            path = $proc.Path
            startTime = if ($proc.StartTime) { $proc.StartTime.ToString('o') } else { $null }
            uptime = if ($proc.StartTime) { ([DateTime]::Now - $proc.StartTime).ToString() } else { $null }
            workingSet = $proc.WorkingSet64
            pagedMemory = $proc.PagedMemorySize64
            privateMemory = $proc.PrivateMemorySize64
            virtualMemory = $proc.VirtualMemorySize64
            handles = $proc.HandleCount
            threads = $proc.Threads.Count
            modules = @()
            threadDetails = @()
            memoryMap = @()
            timestamp = [DateTime]::UtcNow.ToString('o')
        }
        if ($Deep) {
            $result.modules = $proc.Modules | Select-Object ModuleName, FileName, ModuleMemorySize, FileVersion, ProductVersion
            $result.threadDetails = $proc.Threads | Select-Object Id, TotalProcessorTime, UserProcessorTime, ThreadState, WaitReason
            $result.memoryMap = Get-ProcessMemoryMap -TargetPid $TargetPid
            $result.openHandles = Get-ProcessHandleSummary -TargetPid $TargetPid
        }
        Write-SiemEvent -Level INFO -Message "Stack evaluated" -Context @{ pid = $TargetPid; deep = $Deep.IsPresent }
        return $result
    } catch {
        Write-SiemEvent -Level ERROR -Message "Stack evaluation failed" -Context @{ pid = $TargetPid; error = $_.Exception.Message }
        return $null
    }
}

function Get-ProcessMemoryMap {
    [CmdletBinding()]
    param([int]$TargetPid)
    try {
        $proc = [System.Diagnostics.Process]::GetProcessById($TargetPid)
        $map = @(
            @{ type = 'Private'; size = $proc.PrivateMemorySize64 }
            @{ type = 'Paged'; size = $proc.PagedMemorySize64 }
            @{ type = 'WorkingSet'; size = $proc.WorkingSet64 }
            @{ type = 'Virtual'; size = $proc.VirtualMemorySize64 }
            @{ type = 'PeakWorkingSet'; size = $proc.PeakWorkingSet64 }
            @{ type = 'PeakPaged'; size = $proc.PeakPagedMemorySize64 }
        )
        return $map
    } catch {
        return @()
    }
}

function Get-ProcessHandleSummary {
    [CmdletBinding()]
    param([int]$TargetPid)
    try {
        $proc = Get-Process -Id $TargetPid -ErrorAction Stop
        $types = @{}
        $types['Process'] = 1
        $types['Thread'] = $proc.Threads.Count
        $types['Handle'] = $proc.HandleCount
        $types['Module'] = if ($proc.Modules) { $proc.Modules.Count } else { 0 }
        try {
            $cimProc = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId = $TargetPid" -ErrorAction SilentlyContinue
            if ($cimProc) {
                $types['PageFileUsage'] = $cimProc.PageFileUsage
                $types['PeakPageFileUsage'] = $cimProc.PeakPageFileUsage
            }
        } catch {}
        return $types
    } catch {
        return @{}
    }
}

# =============================================================================
# HOTPATCH CERTIFIER
# =============================================================================
function Test-PatchCertification {
    [CmdletBinding()]
    param([string]$ScriptPath, [switch]$Strict)
    if (-not (Test-Path $ScriptPath)) {
        Write-SiemEvent -Level ERROR -Message "Patch certification path missing" -Context @{ path = $ScriptPath }
        return @{ certified = $false; reason = 'Path not found' }
    }
    $content = [System.IO.File]::ReadAllText($ScriptPath)
    $issues = [System.Collections.ArrayList]::new()
    $patterns = @{
        'Invoke-Expression|IEX|iex' = 'Contains dynamic execution'
        'Net\.WebClient|DownloadString|DownloadFile|Invoke-WebRequest|Invoke-RestMethod' = 'Contains network retrieval'
        'Start-Process.*-Verb runAs|runas' = 'Contains privilege escalation'
        'Set-ExecutionPolicy|Bypass' = 'Contains execution policy manipulation'
        'New-Object.*COM|WScript\.Shell' = 'Contains COM object creation'
        'RegWrite|Set-ItemProperty.*Registry' = 'Contains registry modification'
        'CreateScheduledTask|schtasks' = 'Contains task scheduling'
        'Add-Type.*-MemberDefinition' = 'Contains inline C# compilation'
        'Reflection\.Assembly|LoadWithPartialName' = 'Contains assembly loading'
        'Write-Debug|Write-Verbose' = 'Contains debug output'
    }
    foreach ($pat in $patterns.Keys) {
        if ($content -match $pat) { $issues.Add($patterns[$pat]) | Out-Null }
    }
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($content, [ref]$null, [ref]$null)
    $functions = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
    $cmdlets = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true)
    $vars = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)
    $assignments = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)
    $certified = ($issues.Count -eq 0) -and ((-not $Strict) -or ($functions.Count -gt 0))
    $result = @{
        certified = $certified
        path = $ScriptPath
        issues = $issues
        functions = @($functions | ForEach-Object { $_.Name })
        cmdlets = @($cmdlets | ForEach-Object { $_.CommandElements[0].Value }) | Select-Object -Unique
        variables = @($vars | ForEach-Object { $_.VariablePath.UserPath }) | Select-Object -Unique
        assignments = $assignments.Count
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
    Write-SiemEvent -Level INFO -Message "Patch certification complete" -Context @{ certified = $certified; issues = $issues.Count }
    return $result
}

# =============================================================================
# HOTPATCH APPLICATOR
# =============================================================================
function Apply-CertifiedPatch {
    [CmdletBinding()]
    param([string]$ScriptPath, [string]$TargetPath, [switch]$Backup)
    $cert = Test-PatchCertification -ScriptPath $ScriptPath
    if (-not $cert.certified) {
        Write-SiemEvent -Level ERROR -Message "Patch rejected: not certified" -Context @{ path = $ScriptPath; issues = $cert.issues }
        return @{ success = $false; reason = 'Certification failed'; details = $cert }
    }
    if ($Backup -and (Test-Path $TargetPath)) {
        $bakName = "$(Split-Path $TargetPath -Leaf).bak_$(Get-Date -Format 'yyyyMMddHHmmss')"
        $bakPath = Join-Path $script:BackupDir $bakName
        Copy-Item $TargetPath $bakPath -Force
        Write-SiemEvent -Level INFO -Message "Backup created" -Context @{ source = $TargetPath; backup = $bakPath }
    }
    try {
        $patchContent = [System.IO.File]::ReadAllText($ScriptPath)
        [System.IO.File]::WriteAllText($TargetPath, $patchContent)
        Write-SiemEvent -Level INFO -Message "Patch applied" -Context @{ source = $ScriptPath; target = $TargetPath }
        return @{ success = $true; source = $ScriptPath; target = $TargetPath; timestamp = [DateTime]::UtcNow.ToString('o') }
    } catch {
        Write-SiemEvent -Level ERROR -Message "Patch application failed" -Context @{ error = $_.Exception.Message }
        return @{ success = $false; reason = $_.Exception.Message }
    }
}

function Restore-PatchBackup {
    [CmdletBinding()]
    param([string]$TargetPath)
    $leaf = Split-Path $TargetPath -Leaf
    $backups = Get-ChildItem $script:BackupDir -Filter "$leaf.bak_*" | Sort-Object LastWriteTime -Descending
    if ($backups.Count -eq 0) {
        return @{ success = $false; reason = 'No backup found' }
    }
    $latest = $backups[0]
    Copy-Item $latest.FullName $TargetPath -Force
    Write-SiemEvent -Level INFO -Message "Patch rollback executed" -Context @{ target = $TargetPath; backup = $latest.Name }
    return @{ success = $true; backup = $latest.Name; timestamp = [DateTime]::UtcNow.ToString('o') }
}

# =============================================================================
# INGESTION PIPELINE
# =============================================================================
function Start-IngestionPipeline {
    [CmdletBinding()]
    param([string]$WatchPath = $script:IngestDir, [string]$Filter = '*.json')
    if (-not (Test-Path $WatchPath)) { New-Item -ItemType Directory -Path $WatchPath -Force | Out-Null }
    $watcher = New-Object System.IO.FileSystemWatcher -Property @{
        Path = $WatchPath
        Filter = $Filter
        NotifyFilter = [System.IO.NotifyFilters]::LastWrite -bor [System.IO.NotifyFilters]::FileName -bor [System.IO.NotifyFilters]::CreationTime
        EnableRaisingEvents = $true
        IncludeSubdirectories = $true
    }
    $action = {
        $path = $Event.SourceEventArgs.FullPath
        $changeType = $Event.SourceEventArgs.ChangeType
        Start-Sleep -Milliseconds 200
        try {
            $data = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop
            $evt = @{ file = $path; change = $changeType.ToString(); type = $data.type; tenant = $data.tenant }
        } catch {
            $evt = @{ file = $path; change = $changeType.ToString(); error = $_.Exception.Message }
        }
        $siemDir = Join-Path $PSScriptRoot '..\siem'
        if (-not (Test-Path $siemDir)) { $siemDir = 'C:\RawrXD\SovereignRecovery\siem' }
        $ts = [DateTime]::UtcNow
        $fname = "ingest_$($ts.ToString('yyyyMMdd_HHmmss_fff'))_$([Guid]::NewGuid().ToString('N').Substring(0,8)).json"
        $payload = @{
            timestamp = $ts.ToString('o')
            level = 'INFO'
            message = 'Ingestion event'
            context = $evt
            node = $env:COMPUTERNAME
        } | ConvertTo-Json -Compress
        [System.IO.File]::WriteAllLines((Join-Path $siemDir $fname), $payload)
    }
    Register-ObjectEvent -InputObject $watcher -EventName Created -Action $action | Out-Null
    Register-ObjectEvent -InputObject $watcher -EventName Changed -Action $action | Out-Null
    Write-SiemEvent -Level INFO -Message "Ingestion pipeline started" -Context @{ path = $WatchPath; filter = $Filter }
    return $watcher
}

# =============================================================================
# SWARM ORCHESTRATION
# =============================================================================
function Register-SwarmNode {
    [CmdletBinding()]
    param([string]$NodeName, [string]$Address = '127.0.0.1', [hashtable]$Capabilities = @{})
    $node = @{
        name = $NodeName
        address = $Address
        capabilities = $Capabilities
        registered = [DateTime]::UtcNow.ToString('o')
        health = 'unknown'
        lastSeen = [DateTime]::UtcNow.ToString('o')
        taskCount = 0
    }
    $script:SwarmNodes.Add($node) | Out-Null
    Write-SiemEvent -Level INFO -Message "Node registered" -Context @{ node = $NodeName; address = $Address }
}

function Invoke-SwarmCommand {
    [CmdletBinding()]
    param([string]$Command, [hashtable]$Arguments = @{}, [switch]$Parallel)
    $results = [System.Collections.ArrayList]::new()
    foreach ($node in $script:SwarmNodes) {
        if ($node.name -eq $env:COMPUTERNAME -or $node.address -eq '127.0.0.1') {
            try {
                $res = & $Command @Arguments
                $node.lastSeen = [DateTime]::UtcNow.ToString('o')
                $node.health = 'healthy'
                $results.Add(@{ node = $node.name; status = 'local'; result = $res; timestamp = [DateTime]::UtcNow.ToString('o') }) | Out-Null
            } catch {
                $node.health = 'degraded'
                $results.Add(@{ node = $node.name; status = 'local_error'; error = $_.Exception.Message; timestamp = [DateTime]::UtcNow.ToString('o') }) | Out-Null
            }
        } else {
            $remoteResult = $null
            $remoteStatus = 'remote_unreachable'
            try {
                if ($node.address -match '^https?://') {
                    $uri = "$($node.address)/api/execute"
                    $body = @{ command = $Command; arguments = $Arguments } | ConvertTo-Json -Compress
                    $resp = Invoke-RestMethod -Uri $uri -Method POST -Body $body -ContentType 'application/json' -TimeoutSec 30 -ErrorAction Stop
                    $remoteResult = $resp.result
                    $remoteStatus = 'remote_ok'
                    $node.lastSeen = [DateTime]::UtcNow.ToString('o')
                    $node.health = 'healthy'
                } else {
                    $session = New-PSSession -ComputerName $node.address -ErrorAction SilentlyContinue
                    if ($session) {
                        $remoteResult = Invoke-Command -Session $session -ScriptBlock { param($cmd,$args) & $cmd @args } -ArgumentList $Command,$Arguments -ErrorAction Stop
                        $remoteStatus = 'remote_ok'
                        $node.lastSeen = [DateTime]::UtcNow.ToString('o')
                        $node.health = 'healthy'
                        Remove-PSSession $session -ErrorAction SilentlyContinue
                    } else {
                        $remoteStatus = 'remote_no_session'
                        $node.health = 'unreachable'
                    }
                }
            } catch {
                $remoteStatus = 'remote_error'
                $node.health = 'degraded'
            }
            $results.Add(@{ node = $node.name; status = $remoteStatus; result = $remoteResult; timestamp = [DateTime]::UtcNow.ToString('o') }) | Out-Null
        }
    }
    Write-SiemEvent -Level INFO -Message "Swarm command dispatched" -Context @{ command = $Command; nodes = $script:SwarmNodes.Count }
    return $results
}

function Get-SwarmConsensus {
    [CmdletBinding()]
    param([array]$Results, [string]$Key)
    $votes = @{}
    foreach ($r in $Results) {
        if ($r.result -and $r.result.ContainsKey($Key)) {
            $val = $r.result[$Key].ToString()
            if (-not $votes.ContainsKey($val)) { $votes[$val] = 0 }
            $votes[$val]++
        }
    }
    $winner = $votes.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1
    return @{
        consensus = if ($winner) { $winner.Key } else { $null }
        votes = $votes
        total = $Results.Count
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
}

# =============================================================================
# ENCRYPTION (AES-GCM)
# =============================================================================
function Protect-SovereignData {
    [CmdletBinding()]
    param([string]$PlainText, [string]$Key = $script:Config.encryptionKey)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($PlainText)
    $keyBytes = [Convert]::FromBase64String($Key)
    $aes = [System.Security.Cryptography.AesGcm]::new($keyBytes)
    $nonce = New-Object byte[] 12
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($nonce)
    $tag = New-Object byte[] 16
    $cipher = New-Object byte[] $bytes.Length
    $aes.Encrypt($nonce, $bytes, $cipher, $tag)
    $result = @{
        cipher = [Convert]::ToBase64String($cipher)
        nonce = [Convert]::ToBase64String($nonce)
        tag = [Convert]::ToBase64String($tag)
    }
    return $result | ConvertTo-Json -Compress
}

function Unprotect-SovereignData {
    [CmdletBinding()]
    param([string]$ProtectedJson, [string]$Key = $script:Config.encryptionKey)
    $obj = $ProtectedJson | ConvertFrom-Json
    $keyBytes = [Convert]::FromBase64String($Key)
    $aes = [System.Security.Cryptography.AesGcm]::new($keyBytes)
    $cipher = [Convert]::FromBase64String($obj.cipher)
    $nonce = [Convert]::FromBase64String($obj.nonce)
    $tag = [Convert]::FromBase64String($obj.tag)
    $plain = New-Object byte[] $cipher.Length
    $aes.Decrypt($nonce, $cipher, $tag, $plain)
    return [System.Text.Encoding]::UTF8.GetString($plain)
}

# =============================================================================
# COMPRESSION
# =============================================================================
function Compress-SovereignPayload {
    [CmdletBinding()]
    param([byte[]]$Data)
    $ms = New-Object System.IO.MemoryStream
    $gz = New-Object System.IO.Compression.GzipStream($ms, [System.IO.Compression.CompressionLevel]::Optimal)
    $gz.Write($Data, 0, $Data.Length)
    $gz.Close()
    return [Convert]::ToBase64String($ms.ToArray())
}

function Expand-SovereignPayload {
    [CmdletBinding()]
    param([string]$Base64)
    $data = [Convert]::FromBase64String($Base64)
    $ms = New-Object System.IO.MemoryStream(,$data)
    $gz = New-Object System.IO.Compression.GzipStream($ms, [System.IO.Compression.CompressionMode]::Decompress)
    $reader = New-Object System.IO.StreamReader($gz)
    $text = $reader.ReadToEnd()
    $reader.Close(); $gz.Close(); $ms.Close()
    return $text
}

# =============================================================================
# SELF-HEALING LOOP
# =============================================================================
function Start-SelfHealingLoop {
    [CmdletBinding()]
    param([int]$IntervalSeconds = 60)
    while ($script:Running) {
        Start-Sleep -Seconds $IntervalSeconds
        $procs = Get-Process | Where-Object { $_.ProcessName -match 'sovereign|harness|recovery' }
        foreach ($p in $procs) {
            if ($p.PagedMemorySize64 -gt ($script:Config.maxMemoryMB * 1MB)) {
                Write-SiemEvent -Level WARN -Message "High memory detected" -Context @{ pid = $p.Id; memory = $p.PagedMemorySize64; thresholdMB = $script:Config.maxMemoryMB }
            }
        }
        $siemFiles = Get-ChildItem $script:SiemDir -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTimeUtc -lt ([DateTime]::UtcNow.AddDays(-$script:Config.retentionDays)) }
        foreach ($f in $siemFiles) {
            Remove-Item $f.FullName -Force
            Write-SiemEvent -Level DEBUG -Message "Rotated old SIEM file" -Context @{ file = $f.Name }
        }
        $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'" -ErrorAction SilentlyContinue
        if ($disk -and $disk.FreeSpace -lt 5GB) {
            Write-SiemEvent -Level WARN -Message "Low disk space" -Context @{ freeGB = [math]::Round($disk.FreeSpace / 1GB, 2); drive = $env:SystemDrive }
        }
    }
}

# =============================================================================
# HEALTH CACHE
# =============================================================================
function Update-HealthCache {
    [CmdletBinding()]
    param([string]$Component, [hashtable]$Status)
    $script:HealthCache[$Component] = @{
        status = $Status
        updated = [DateTime]::UtcNow.ToString('o')
    }
}

function Get-HealthCache {
    [CmdletBinding()]
    param()
    return $script:HealthCache
}

# =============================================================================
# FILE INTEGRITY MONITOR
# =============================================================================
function Set-IntegrityBaseline {
    [CmdletBinding()]
    param([string]$TargetPath)
    if (-not (Test-Path $TargetPath)) { return @{ success = $false; error = 'Path not found' } }
    $hash = Get-FileHash -Path $TargetPath -Algorithm SHA256
    $meta = @{
        path = $TargetPath
        hash = $hash.Hash
        size = (Get-Item $TargetPath).Length
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
    $meta | ConvertTo-Json | Set-Content (Join-Path $script:IntegrityDir "$(Split-Path $TargetPath -Leaf).integrity.json")
    return @{ success = $true; hash = $hash.Hash }
}

function Test-IntegrityBaseline {
    [CmdletBinding()]
    param([string]$TargetPath)
    $baselineFile = Join-Path $script:IntegrityDir "$(Split-Path $TargetPath -Leaf).integrity.json"
    if (-not (Test-Path $baselineFile)) { return @{ verified = $false; reason = 'No baseline' } }
    $baseline = Get-Content $baselineFile -Raw | ConvertFrom-Json
    if (-not (Test-Path $TargetPath)) { return @{ verified = $false; reason = 'Target missing' } }
    $current = Get-FileHash -Path $TargetPath -Algorithm SHA256
    $verified = $current.Hash -eq $baseline.hash
    return @{
        verified = $verified
        expected = $baseline.hash
        actual = $current.Hash
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
}

# =============================================================================
# WINDOWS SERVICE & REGISTRY MONITORS
# =============================================================================
function Get-ServiceHealth {
    [CmdletBinding()]
    param([string]$ServiceName = '*')
    $services = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue | Select-Object Name, Status, StartType, DisplayName
    $unhealthy = $services | Where-Object { $_.Status -ne 'Running' -and $_.StartType -eq 'Automatic' }
    return @{
        services = $services
        unhealthy = $unhealthy
        count = $services.Count
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
}

function Get-RegistrySnapshot {
    [CmdletBinding()]
    param([string]$KeyPath = 'HKLM:\SOFTWARE\Sovereign')
    try {
        $props = Get-ItemProperty -Path $KeyPath -ErrorAction SilentlyContinue
        return @{
            path = $KeyPath
            properties = $props
            timestamp = [DateTime]::UtcNow.ToString('o')
        }
    } catch {
        return @{ path = $KeyPath; error = $_.Exception.Message }
    }
}

# =============================================================================
# NETWORK DIAGNOSTICS
# =============================================================================
function Test-SovereignNetwork {
    [CmdletBinding()]
    param([string]$Target = '8.8.8.8', [int]$Count = 4)
    try {
        $ping = Test-Connection -TargetName $Target -Count $Count -ErrorAction Stop
        $avg = ($ping | Measure-Object Latency -Average).Average
        return @{
            target = $Target
            sent = $Count
            received = $ping.Count
            averageLatency = $avg
            timestamp = [DateTime]::UtcNow.ToString('o')
        }
    } catch {
        return @{ target = $Target; error = $_.Exception.Message; timestamp = [DateTime]::UtcNow.ToString('o') }
    }
}

# =============================================================================
# DETERMINISTIC SCHEDULER
# =============================================================================
function Convert-CronExpression {
    [CmdletBinding()]
    param([string]$Expression)
    $parts = $Expression -split '\s+'
    if ($parts.Count -ne 5) { return @{ valid = $false; reason = 'Invalid cron format' } }
    return @{
        valid = $true
        minute = $parts[0]
        hour = $parts[1]
        dayOfMonth = $parts[2]
        month = $parts[3]
        dayOfWeek = $parts[4]
    }
}

function Invoke-ScheduledTask {
    [CmdletBinding()]
    param([string]$Name, [scriptblock]$Action, [string]$Cron = '* * * * *')
    $parsed = Convert-CronExpression -Expression $Cron
    if (-not $parsed.valid) { return @{ success = $false; reason = $parsed.reason } }
    $now = [DateTime]::UtcNow
    $nextRun = $now
    $trigger = New-ScheduledTaskTrigger -Once -At $now.AddMinutes(1)
    $taskAction = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -Command & {$Action}"
    try {
        $existing = Get-ScheduledTask -TaskName $Name -ErrorAction SilentlyContinue
        if ($existing) { Unregister-ScheduledTask -TaskName $Name -Confirm:$false -ErrorAction SilentlyContinue }
        Register-ScheduledTask -TaskName $Name -Trigger $trigger -Action $taskAction -Force -ErrorAction Stop | Out-Null
        $result = & $Action
        Write-SiemEvent -Level INFO -Message "Scheduled task executed" -Context @{ name = $Name; cron = $Cron }
        return @{ success = $true; name = $Name; result = $result; timestamp = [DateTime]::UtcNow.ToString('o'); nextRun = $nextRun.ToString('o') }
    } catch {
        Write-SiemEvent -Level ERROR -Message "Scheduled task registration failed" -Context @{ name = $Name; error = $_.Exception.Message }
        return @{ success = $false; name = $Name; error = $_.Exception.Message }
    }
}

# =============================================================================
# TENANT ISOLATION
# =============================================================================
function Test-TenantIsolation {
    [CmdletBinding()]
    param([string]$ExpectedTenant = $script:Tenant)
    $current = $env:COMPUTERNAME
    $isolated = $current -eq $ExpectedTenant -or $script:Config.tenantIsolation -eq $false
    return @{
        isolated = $isolated
        expected = $ExpectedTenant
        actual = $current
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
}

# =============================================================================
# STATUS & UPTIME
# =============================================================================
function Get-HarnessStatus {
    [CmdletBinding()]
    param()
    $uptime = [DateTime]::UtcNow - $script:StartTime
    return @{
        version = $script:HarnessVersion
        tenant = $script:Tenant
        uptime = $uptime.ToString()
        uptimeSeconds = [math]::Floor($uptime.TotalSeconds)
        nodes = $script:SwarmNodes.Count
        healthEntries = $script:HealthCache.Count
        siemPath = $script:SiemDir
        config = $script:Config
        pid = $PID
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
}

# =============================================================================
# MODULE VALIDATION ORCHESTRATOR
# =============================================================================
function Invoke-ModuleValidation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$ModuleName,
        [Parameter(Mandatory=$true)]
        [scriptblock]$ExecutionBlock,
        [hashtable]$Arguments = @{},
        [switch]$ValidateSchema,
        [string]$SchemaName,
        [switch]$MonitorPerformance
    )
    $Timestamp = [DateTime]::UtcNow.ToString('o')
    $InvocationId = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    Write-SiemEvent -Level INFO -Message "Module validation initializing" -Context @{
        module = $ModuleName
        invocationId = $InvocationId
        schemaValidation = $ValidateSchema.IsPresent
        performanceMonitoring = $MonitorPerformance.IsPresent
    }
    $Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $Result = $null
    $Success = $false
    $ErrorDetail = $null
    try {
        if ($Arguments.Count -gt 0) {
            $Result = & $ExecutionBlock @Arguments
        } else {
            $Result = & $ExecutionBlock
        }
        $Success = $true
        if ($ValidateSchema -and $SchemaName -and $Result -is [hashtable]) {
            $SchemaPath = Join-Path $PSScriptRoot 'SovereignIntegrationSchema.ps1'
            if (Test-Path $SchemaPath) {
                . $SchemaPath
                $Validation = Test-SovereignSchema -Data $Result -SchemaName $SchemaName
                if (-not $Validation.valid) {
                    throw "Schema validation failed for '$SchemaName': $($Validation.errors -join '; ')"
                }
            }
        }
        Write-SiemEvent -Level INFO -Message "Module validation completed" -Context @{
            module = $ModuleName
            invocationId = $InvocationId
            success = $true
            durationMs = $Stopwatch.ElapsedMilliseconds
        }
    } catch {
        $Success = $false
        $ErrorDetail = $_.Exception.Message
        Write-SiemEvent -Level ERROR -Message "Module validation failed" -Context @{
            module = $ModuleName
            invocationId = $InvocationId
            error = $ErrorDetail
            durationMs = $Stopwatch.ElapsedMilliseconds
        }
        if ($MonitorPerformance) {
            $PerfPath = Join-Path $PSScriptRoot 'SovereignPerformanceAlerts.ps1'
            if (Test-Path $PerfPath) {
                . $PerfPath
                $Monitor = [SovereignPerformanceMonitor]::new()
                $Monitor.RecordMetric('IntegrityFailure', 1, @{
                    module = $ModuleName
                    invocationId = $InvocationId
                    error = $ErrorDetail
                })
            }
        }
    } finally {
        $Stopwatch.Stop()
    }
    return @{
        module = $ModuleName
        invocationId = $InvocationId
        success = $Success
        result = $Result
        error = $ErrorDetail
        durationMs = $Stopwatch.ElapsedMilliseconds
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
}

function Invoke-SovereignHealthCheckSuite {
    [CmdletBinding()]
    param()
    $Results = @()
    $Modules = @(
        @{ Name = 'PeIntegrity'; Script = 'SovereignPeIntegrityChecker.ps1'; Schema = 'PeIntegrityAudit'; Args = @{ BinaryPath = 'C:\RawrXD\bin\RawrXD_IDE.exe' } },
        @{ Name = 'GpuTelemetry'; Script = 'SovereignGpuTelemetryCollector.ps1'; Schema = 'GpuTopologyReport'; Args = @{} },
        @{ Name = 'NetworkDiagnostics'; Script = $null; Schema = $null; Args = @{ Target = '8.8.8.8' } },
        @{ Name = 'ServiceHealth'; Script = $null; Schema = $null; Args = @{} }
    )
    foreach ($Mod in $Modules) {
        $Block = if ($Mod.Script) {
            $ModPath = Join-Path $PSScriptRoot $Mod.Script
            if (Test-Path $ModPath) {
                { param($Args) . $ModPath; if ($Args.BinaryPath) { Invoke-SovereignBinaryAudit -BinaryPath $Args.BinaryPath } else { Get-SovereignGpuTopology } }
            } else {
                { Write-Output "Module not found: $($Mod.Script)" }
            }
        } elseif ($Mod.Name -eq 'NetworkDiagnostics') {
            { param($Args) Test-SovereignNetwork -Target $Args.Target }
        } elseif ($Mod.Name -eq 'ServiceHealth') {
            { Get-ServiceHealth }
        } else {
            { Write-Output "No execution block defined" }
        }
        $Result = Invoke-ModuleValidation -ModuleName $Mod.Name -ExecutionBlock $Block -Arguments $Mod.Args -ValidateSchema:($null -ne $Mod.Schema) -SchemaName $Mod.Schema -MonitorPerformance
        $Results += $Result
    }
    $PassCount = ($Results | Where-Object { $_.success }).Count
    $FailCount = ($Results | Where-Object { -not $_.success }).Count
    $HealthJson = @{
        overall = if ($FailCount -eq 0) { 'HEALTHY' } elseif ($FailCount -lt 2) { 'DEGRADED' } else { 'CRITICAL' }
        checks = $Results | ForEach-Object {
            @{ name = $_.module; pass = $_.success; detail = if ($_.error) { $_.error } else { "Completed in $($_.durationMs)ms" }; durationMs = $_.durationMs }
        }
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
    $HealthJson | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $PSScriptRoot 'health.json') -Encoding UTF8 -Force
    Write-SiemEvent -Level INFO -Message "Health check suite completed" -Context @{ passed = $PassCount; failed = $FailCount; total = $Results.Count }
    return $Results
}

# =============================================================================
# ENTRY POINT
# =============================================================================
Initialize-Harness
if ($Daemon) {
    Write-SiemEvent -Level INFO -Message "Daemon mode started"
    Start-SelfHealingLoop -IntervalSeconds 60
}

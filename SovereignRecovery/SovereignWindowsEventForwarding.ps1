# C:\RawrXD\SovereignRecovery\SovereignWindowsEventForwarding.ps1
# Layers: Layer 9 (Observability & Telemetry)
# Purpose: Configures Windows Event Forwarding (WEF) and EventLog subscriptions
#          to automatically ingest health.json, performance alerts, and SIEM events
#          into external SIEM solutions (Splunk, Sentinel, Elastic, etc.)

class SovereignWefConfigurator {
    [string]$SubscriptionName
    [string]$LogName
    [string]$HealthJsonPath
    [string]$AlertLogPath
    [string]$SiemDirectory
    [string]$RemoteCollector
    [int]$BatchSize
    [int]$ForwardIntervalSeconds

    SovereignWefConfigurator() {
        $this.SubscriptionName = 'SovereignRecovery-Forwarder'
        $this.LogName = 'SovereignRecovery/Operational'
        $this.HealthJsonPath = 'C:\RawrXD\SovereignRecovery\health.json'
        $this.AlertLogPath = 'C:\RawrXD\SovereignRecovery\performance_alerts.jsonl'
        $this.SiemDirectory = 'C:\RawrXD\SovereignRecovery\siem'
        $this.RemoteCollector = 'collector.sovereign.local'
        $this.BatchSize = 100
        $this.ForwardIntervalSeconds = 60
    }

    [void] InitializeEventLogSource() {
        $SourceName = 'SovereignRecovery'
        if (-not [System.Diagnostics.EventLog]::SourceExists($SourceName)) {
            try {
                New-EventLog -LogName Application -Source $SourceName -ErrorAction Stop
                Write-Output "[WEF] Event log source '$SourceName' registered in Application log."
            } catch {
                Write-Warning "[WEF] Failed to register event log source (requires elevation): $($_.Exception.Message)"
            }
        }
        if (-not [System.Diagnostics.EventLog]::Exists($this.LogName)) {
            try {
                New-WinEvent -ProviderName 'Microsoft-Windows-Eventlog' -Id 1000 -Payload @("Created custom log $this.LogName") -ErrorAction SilentlyContinue
            } catch {}
        }
    }

    [void] WriteStructuredEvent([string]$Level,[string]$Message,[hashtable]$StructuredData) {
        $EventId = switch ($Level) {
            'INFO'    { 1001 }
            'WARN'    { 1002 }
            'ERROR'   { 1003 }
            'CRITICAL'{ 1004 }
            default   { 1000 }
        }
        $JsonPayload = $StructuredData | ConvertTo-Json -Compress -Depth 5
        $FormattedMessage = "$Message | JSON=$JsonPayload"
        try {
            Write-EventLog -LogName Application -Source 'SovereignRecovery' -EventId $EventId -EntryType $Level -Message $FormattedMessage -ErrorAction Stop
        } catch {
            Write-Warning "[WEF] Event log write failed: $($_.Exception.Message)"
        }
    }

    [void] ForwardHealthCache() {
        if (-not (Test-Path $this.HealthJsonPath)) {
            Write-Warning "[WEF] Health cache not found at $($this.HealthJsonPath)"
            return
        }
        try {
            $HealthData = Get-Content $this.HealthJsonPath -Raw | ConvertFrom-Json
            $this.WriteStructuredEvent('INFO', 'Health cache forwarded', @{
                overall = $HealthData.overall
                checkCount = $HealthData.checks.Count
                timestamp = $HealthData.timestamp
                sourceFile = $this.HealthJsonPath
            })
            Write-Output "[WEF] Health cache forwarded: $($HealthData.overall)"
        } catch {
            Write-Warning "[WEF] Health cache forward failed: $($_.Exception.Message)"
        }
    }

    [void] ForwardPerformanceAlerts() {
        if (-not (Test-Path $this.AlertLogPath)) {
            Write-Warning "[WEF] Alert log not found at $($this.AlertLogPath)"
            return
        }
        $Lines = Get-Content $this.AlertLogPath -ErrorAction SilentlyContinue | Select-Object -Last $this.BatchSize
        $Forwarded = 0
        foreach ($Line in $Lines) {
            try {
                $Alert = $Line | ConvertFrom-Json
                $Severity = switch ($Alert.severity) {
                    'critical' { 'CRITICAL' }
                    'warning'  { 'WARN' }
                    default    { 'INFO' }
                }
                $this.WriteStructuredEvent($Severity, "Performance alert: $($Alert.metric) = $($Alert.value)", @{
                    metric = $Alert.metric
                    value = $Alert.value
                    threshold = $Alert.threshold
                    node = $Alert.node
                })
                $Forwarded++
            } catch {}
        }
        Write-Output "[WEF] Forwarded $Forwarded performance alerts to Windows Event Log"
    }

    [void] ForwardSiemBatch() {
        $Files = Get-ChildItem $this.SiemDirectory -Filter '*.json' -ErrorAction SilentlyContinue | Select-Object -First $this.BatchSize
        $Forwarded = 0
        foreach ($File in $Files) {
            try {
                $Payload = Get-Content $File.FullName -Raw | ConvertFrom-Json
                $Level = if ($Payload.level) { $Payload.level } else { 'INFO' }
                $this.WriteStructuredEvent($Level, $Payload.message, @{
                    tenant = $Payload.tenant
                    node = $Payload.node
                    version = $Payload.version
                    context = $Payload.context
                    sourceFile = $File.Name
                })
                $Forwarded++
            } catch {}
        }
        Write-Output "[WEF] Forwarded $Forwarded SIEM events to Windows Event Log"
    }

    [void] ConfigureSubscription([string]$CollectorAddress) {
        if ($CollectorAddress) { $this.RemoteCollector = $CollectorAddress }
        $SubConfig = @"
<Subscription xmlns="http://schemas.microsoft.com/2006/03/windows/events/subscription">
    <SubscriptionId>$($this.SubscriptionName)</SubscriptionId>
    <SubscriptionType>SourceInitiated</SubscriptionType>
    <Description>SovereignRecovery telemetry forwarding to $CollectorAddress</Description>
    <Enabled>true</Enabled>
    <Uri>http://schemas.microsoft.com/wbem/wsman/1/windows/EventLog</Uri>
    <ConfigurationMode>Custom</ConfigurationMode>
    <Delivery Mode="Push">
        <Batching>
            <MaxItems>$($this.BatchSize)</MaxItems>
            <MaxLatencyTime>30000</MaxLatencyTime>
        </Batching>
        <PushSettings>
            <Heartbeat Interval="60000"/>
        </PushSettings>
    </Delivery>
    <Query>
        <![CDATA[
            <QueryList>
                <Query Id="0" Path="Application">
                    <Select Path="Application">*[System[Provider[@Name='SovereignRecovery']]]</Select>
                </Query>
            </QueryList>
        ]]>
    </Query>
    <ReadExistingEvents>true</ReadExistingEvents>
    <TransportName>HTTP</TransportName>
    <ContentFormat>RenderedText</ContentFormat>
    <Locale Language="en-US"/>
    <LogFile>$($this.LogName)</LogFile>
    <PublisherName>Microsoft-Windows-EventCollector</PublisherName>
</Subscription>
"@
        $SubPath = Join-Path 'C:\RawrXD\SovereignRecovery' "$($this.SubscriptionName).xml"
        $SubConfig | Set-Content $SubPath -Encoding UTF8 -Force
        Write-Output "[WEF] Subscription configuration written to $SubPath"
        Write-Output "[WEF] To activate: wecutil cs '$SubPath' (requires elevation)"
    }

    [void] StartContinuousForwarder() {
        $this.InitializeEventLogSource()
        Write-Output "[WEF] Continuous forwarder started (interval: $($this.ForwardIntervalSeconds)s)"
        while ($true) {
            $this.ForwardHealthCache()
            $this.ForwardPerformanceAlerts()
            $this.ForwardSiemBatch()
            Start-Sleep -Seconds $this.ForwardIntervalSeconds
        }
    }
}

function Initialize-SovereignWef {
    param(
        [string]$CollectorAddress = 'collector.sovereign.local',
        [int]$IntervalSeconds = 60
    )
    $Wef = [SovereignWefConfigurator]::new()
    $Wef.RemoteCollector = $CollectorAddress
    $Wef.ForwardIntervalSeconds = $IntervalSeconds
    $Wef.InitializeEventLogSource()
    $Wef.ConfigureSubscription($CollectorAddress)
    Write-Output "[WEF] Windows Event Forwarding initialized for collector: $CollectorAddress"
}

function Start-SovereignWefForwarder {
    param(
        [string]$CollectorAddress = 'collector.sovereign.local',
        [int]$IntervalSeconds = 60
    )
    $Wef = [SovereignWefConfigurator]::new()
    $Wef.RemoteCollector = $CollectorAddress
    $Wef.ForwardIntervalSeconds = $IntervalSeconds
    $Wef.StartContinuousForwarder()
}

function Test-SovereignWefOnce {
    $Wef = [SovereignWefConfigurator]::new()
    $Wef.InitializeEventLogSource()
    $Wef.ForwardHealthCache()
    $Wef.ForwardPerformanceAlerts()
    $Wef.ForwardSiemBatch()
}

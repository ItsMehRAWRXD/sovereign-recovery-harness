# C:\RawrXD\SovereignRecovery\SovereignIntegrationSchema.ps1
# Layers: Layer 10 (Validation & Hardening Grid)
# Purpose: Strict JSON schema definitions and validators for all inter-module data contracts.

$script:SovereignSchemas = @{
    PeIntegrityAudit = @{
        type = 'object'
        required = @('Path','Timestamp','ValidPE','Status')
        properties = @{
            Path = @{ type = 'string'; pattern = '^[A-Za-z]:\\.*\.(exe|dll|sys)$' }
            Timestamp = @{ type = 'integer'; minimum = 1609459200 }
            ValidPE = @{ type = 'boolean' }
            Architecture = @{ type = 'string'; enum = @('x64_PE32+','x86_PE32','UNKNOWN') }
            SizeOfImage = @{ type = 'integer'; minimum = 0 }
            FileLength = @{ type = 'integer'; minimum = 0 }
            Status = @{ type = 'string'; enum = @('INTEGRITY_VERIFIED','CORRUPTED_HEADERS','TAMPERED_OR_NON_PE') }
        }
    }
    ServerBackendTelemetry = @{
        type = 'object'
        required = @('timestamp','tenant','level','message','node','id','version','pid')
        properties = @{
            timestamp = @{ type = 'string'; format = 'date-time' }
            tenant = @{ type = 'string'; minLength = 1 }
            level = @{ type = 'string'; enum = @('INFO','WARN','ERROR','CRITICAL','DEBUG') }
            message = @{ type = 'string'; minLength = 1 }
            context = @{ type = 'object' }
            node = @{ type = 'string'; minLength = 1 }
            id = @{ type = 'string'; pattern = '^[a-f0-9]{16}$' }
            version = @{ type = 'string'; pattern = '^\d+\.\d+\.\d+$' }
            pid = @{ type = 'integer'; minimum = 0 }
        }
    }
    StreamProcessorPayload = @{
        type = 'object'
        required = @('streamId','timestamp','payloadType','content')
        properties = @{
            streamId = @{ type = 'string'; pattern = '^[a-zA-Z0-9_-]+$' }
            timestamp = @{ type = 'integer' }
            payloadType = @{ type = 'string'; enum = @('powershell','json','text','binary') }
            content = @{ type = 'string'; minLength = 0 }
            validated = @{ type = 'boolean' }
            healed = @{ type = 'boolean' }
            patchId = @{ type = 'integer'; minimum = 0 }
        }
    }
    GpuTopologyReport = @{
        type = 'object'
        required = @('Timestamp','Devices')
        properties = @{
            Timestamp = @{ type = 'integer'; minimum = 0 }
            Devices = @{
                type = 'array'
                items = @{
                    type = 'object'
                    required = @('Device','Status')
                    properties = @{
                        Device = @{ type = 'string' }
                        TotalVram = @{ type = 'string'; pattern = '^\d+MB$' }
                        AllocatedVram = @{ type = 'string'; pattern = '^\d+MB$' }
                        FreeVram = @{ type = 'string'; pattern = '^\d+MB$' }
                        GpuUtilization = @{ type = 'string'; pattern = '^\d+%$' }
                        Temperature = @{ type = 'string'; pattern = '^\d+C$' }
                        Status = @{ type = 'string'; enum = @('HEALTHY','THERMAL_THROTTLE','SATURATED','LOW_MEMORY','NO_HARDWARE') }
                    }
                }
            }
        }
    }
    DashboardNodeStatus = @{
        type = 'object'
        required = @('Name','Status','Archives','Pending')
        properties = @{
            Name = @{ type = 'string'; minLength = 1 }
            Status = @{ type = 'string'; enum = @('ONLINE','OFFLINE','UNKNOWN','DEGRADED') }
            Archives = @{ type = 'integer'; minimum = 0 }
            Pending = @{ type = 'integer'; minimum = 0 }
            LastHeartbeat = @{ type = 'string'; format = 'date-time' }
            CpuPercent = @{ type = 'number'; minimum = 0; maximum = 100 }
            MemoryMB = @{ type = 'integer'; minimum = 0 }
        }
    }
    SwarmCommandResult = @{
        type = 'object'
        required = @('node','status','timestamp')
        properties = @{
            node = @{ type = 'string'; minLength = 1 }
            status = @{ type = 'string'; enum = @('local','local_error','remote_ok','remote_error','remote_unreachable','remote_no_session') }
            result = @{ type = 'object' }
            error = @{ type = 'string' }
            timestamp = @{ type = 'string'; format = 'date-time' }
            latencyMs = @{ type = 'integer'; minimum = 0 }
        }
    }
    HealthCacheEntry = @{
        type = 'object'
        required = @('status','updated')
        properties = @{
            status = @{ type = 'object' }
            updated = @{ type = 'string'; format = 'date-time' }
            expiresAt = @{ type = 'string'; format = 'date-time' }
            severity = @{ type = 'string'; enum = @('info','warning','critical') }
        }
    }
    NtpDriftReport = @{
        type = 'object'
        required = @('DriftMs','Timestamp','Status')
        properties = @{
            DriftMs = @{ type = 'integer' }
            Timestamp = @{ type = 'integer' }
            Status = @{ type = 'string'; enum = @('NETWORK_ISOLATED','CRITICAL_SKEW_DETECTED','CHRONOS_SYNCHRONIZED') }
            Action = @{ type = 'string'; enum = @('NONE','RECALIBRATE_TIMING_BOUNDS') }
        }
    }
    FailoverState = @{
        type = 'object'
        required = @('role','activeEndpoint')
        properties = @{
            role = @{ type = 'string'; enum = @('primary','replica') }
            activeEndpoint = @{ type = 'string'; pattern = '^https?://.*' }
            promotedAt = @{ type = 'string'; format = 'date-time' }
            misses = @{ type = 'integer'; minimum = 0 }
        }
    }
}

function Test-SovereignSchemaProperty {
    param(
        [string]$Key,
        $Value,
        [hashtable]$Prop,
        [string]$Path = ''
    )
    $Errors = @()
    $FullPath = if ($Path) { "$Path.$Key" } else { $Key }
    switch ($Prop.type) {
        'string' {
            if ($Value -isnot [string]) { $Errors += "$FullPath must be string, got $($Value.GetType().Name)" }
            if ($Prop.minLength -and $Value.Length -lt $Prop.minLength) { $Errors += "$FullPath length $($Value.Length) < min $($Prop.minLength)" }
            if ($Prop.pattern -and $Value -notmatch $Prop.pattern) { $Errors += "$FullPath value '$Value' does not match pattern $($Prop.pattern)" }
            if ($Prop.enum -and $Value -notin $Prop.enum) { $Errors += "$FullPath value '$Value' not in allowed enum" }
        }
        'integer' {
            if ($Value -isnot [int] -and $Value -isnot [long] -and $Value -isnot [uint32]) { $Errors += "$FullPath must be integer, got $($Value.GetType().Name)" }
            if ($Prop.minimum -ne $null -and $Value -lt $Prop.minimum) { $Errors += "$FullPath value $Value < minimum $($Prop.minimum)" }
        }
        'boolean' {
            if ($Value -isnot [bool]) { $Errors += "$FullPath must be boolean, got $($Value.GetType().Name)" }
        }
        'number' {
            if ($Value -isnot [double] -and $Value -isnot [float] -and $Value -isnot [int]) { $Errors += "$FullPath must be number, got $($Value.GetType().Name)" }
            if ($Prop.minimum -ne $null -and $Value -lt $Prop.minimum) { $Errors += "$FullPath value $Value < minimum $($Prop.minimum)" }
            if ($Prop.maximum -ne $null -and $Value -gt $Prop.maximum) { $Errors += "$FullPath value $Value > maximum $($Prop.maximum)" }
        }
        'array' {
            if ($Value -isnot [array] -and $Value -isnot [System.Collections.ArrayList]) {
                $Errors += "$FullPath must be array, got $($Value.GetType().Name)"
            } elseif ($Prop.items) {
                foreach ($Item in $Value) {
                    if ($Prop.items.type -eq 'object' -and $Prop.items.properties) {
                        foreach ($ItemKey in $Prop.items.properties.Keys) {
                            if ($Item.ContainsKey($ItemKey)) {
                                $Errors += Test-SovereignSchemaProperty -Key $ItemKey -Value $Item[$ItemKey] -Prop $Prop.items.properties[$ItemKey] -Path "$FullPath[]"
                            } elseif ($Prop.items.required -contains $ItemKey) {
                                $Errors += "Missing required field: $FullPath[].$ItemKey"
                            }
                        }
                    } else {
                        $Errors += Test-SovereignSchemaProperty -Key 'item' -Value $Item -Prop $Prop.items -Path "$FullPath[]"
                    }
                }
            }
        }
        'object' {
            if ($Value -isnot [hashtable] -and $Value -isnot [System.Collections.Specialized.OrderedDictionary]) {
                $Errors += "$FullPath must be object, got $($Value.GetType().Name)"
            } elseif ($Prop.properties) {
                foreach ($SubKey in $Prop.properties.Keys) {
                    if ($Value.ContainsKey($SubKey)) {
                        $Errors += Test-SovereignSchemaProperty -Key $SubKey -Value $Value[$SubKey] -Prop $Prop.properties[$SubKey] -Path $FullPath
                    } elseif ($Prop.required -contains $SubKey) {
                        $Errors += "Missing required field: $FullPath.$SubKey"
                    }
                }
            }
        }
    }
    return $Errors
}

function Test-SovereignSchema {
    param(
        [Parameter(Mandatory=$true)]
        [hashtable]$Data,
        [Parameter(Mandatory=$true)]
        [string]$SchemaName
    )
    $Schema = $script:SovereignSchemas[$SchemaName]
    if (-not $Schema) {
        return @{ valid = $false; errors = @("Schema '$SchemaName' not defined") }
    }
    $Errors = @()
    foreach ($RequiredField in $Schema.required) {
        if (-not $Data.ContainsKey($RequiredField)) {
            $Errors += "Missing required field: $RequiredField"
        }
    }
    foreach ($Key in $Data.Keys) {
        if ($Schema.properties.ContainsKey($Key)) {
            $Prop = $Schema.properties[$Key]
            $Value = $Data[$Key]
            $Errors += Test-SovereignSchemaProperty -Key $Key -Value $Value -Prop $Prop
        }
    }
    return @{ valid = ($Errors.Count -eq 0); errors = $Errors; schema = $SchemaName }
}

function Get-SovereignSchemaList {
    return $script:SovereignSchemas.Keys | Sort-Object
}

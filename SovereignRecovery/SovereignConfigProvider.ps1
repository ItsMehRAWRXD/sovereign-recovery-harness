# ==============================================================================
# SECTION 18: SOVEREIGN CONFIGURATION PROVIDER & DYNAMIC SETTINGS GATEWAY
# ==============================================================================
function Set-SovereignConfig {
    param(
        [string]$BackupDirectory = "C:\RawrXD\Backups",
        [string]$InboundStreamPath = "C:\RawrXD\InboundStream",
        [int]$MaxLogRotation = 25,
        [string]$Encoding = "utf8",
        [bool]$AutoHealQuotes = $true,
        [bool]$Persist = $true
    )

    $ConfigPath = "C:\RawrXD\sovereign_config.json"
    $ConfigObject = [PSCustomObject]@{
        BackupDirectory = $BackupDirectory
        InboundStreamPath = $InboundStreamPath
        MaxLogRotation = $MaxLogRotation
        Encoding = $Encoding
        AutoHealQuotes = $AutoHealQuotes
    }

    if ($Persist) {
        try {
            $ConfigObject | ConvertTo-Json -Depth 3 | Out-File -FilePath $ConfigPath -Encoding utf8 -Force
            Write-Host "[CONFIG_GATE] Configuration payload persisted to: $ConfigPath" -ForegroundColor Green
        } catch {
            Write-Warning "Failed to persist configuration: $_"
        }
    }

    return $ConfigObject
}

function Update-SovereignConfig {
    param(
        [hashtable]$Properties
    )

    $ConfigPath = "C:\RawrXD\sovereign_config.json"
    $CurrentConfig = Get-SovereignConfig

    foreach ($Key in $Properties.Keys) {
        if ($CurrentConfig.PSObject.Properties.Name -contains $Key) {
            $CurrentConfig.$Key = $Properties[$Key]
            Write-Host "  [CONFIG_UPDATE] $Key = $($Properties[$Key])" -ForegroundColor Gray
        }
    }

    try {
        $CurrentConfig | ConvertTo-Json -Depth 3 | Out-File -FilePath $ConfigPath -Encoding utf8 -Force
        Write-Host "[CONFIG_GATE] Configuration successfully updated and persisted." -ForegroundColor Green
    } catch {
        Write-Warning "Failed to persist updated configuration: $_"
    }

    return $CurrentConfig
}

# Initialize default configuration if not present
Set-SovereignConfig -Persist $false | Out-Null
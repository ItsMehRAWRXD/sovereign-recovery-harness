#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Beacon Simulator — Realistic telemetry pattern injector.
.DESCRIPTION
    Generates synthetic UDP4 beacons that mimic real RawrZ Payload Builder
    user activity (file ops, crypto, engine loads, stub generation) without
    launching the Electron app. Useful for pipeline validation, load testing,
    and populating the Sovereign Analytics Dashboard with realistic data.
.PARAMETER DurationSeconds
    How long to emit beacons (default: 60).
.PARAMETER RateHz
    Average beacons per second (default: 2).
.PARAMETER BurstMode
    Emit irregular burst patterns to stress-test deduplication.
.EXAMPLE
    .\SovereignBeaconSimulator.ps1 -DurationSeconds 120 -RateHz 5 -BurstMode
#>
param(
    [int]$DurationSeconds = 60,
    [int]$RateHz = 2,
    [switch]$BurstMode
)

Add-Type -AssemblyName System.Net.Sockets

$UdpHost = '127.0.0.1'
$UdpPort = 9999
$udp = [System.Net.Sockets.UdpClient]::new()
$endpoint = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Parse($UdpHost), $UdpPort)

# Realistic action pools weighted by likelihood
$Actions = @(
    @{ Weight = 30; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'FILE_SELECT';     Data = @{ file = 'payload.exe' } },
    @{ Weight = 25; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'FILES_SELECT';    Data = @{ count = 3 } },
    @{ Weight = 20; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'DIR_SELECT';      Data = @{ dir = 'stubs' } },
    @{ Weight = 15; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'HASH_COMPUTE';    Data = @{ file = 'payload.exe' } },
    @{ Weight = 10; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'COMPRESS';        Data = @{ file = 'payload.exe' } },
    @{ Weight = 10; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'DECOMPRESS';      Data = @{ file = 'payload.exe.compressed' } },
    @{ Weight = 8;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ARCHIVE_CREATE';  Data = @{ count = 3; output = 'archive.zip' } },
    @{ Weight = 8;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ARCHIVE_EXTRACT'; Data = @{ archive = 'archive.zip' } },
    @{ Weight = 12; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'TEXT_ENCRYPT';    Data = @{ method = 'aes-256-gcm' } },
    @{ Weight = 12; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'TEXT_DECRYPT';    Data = @{ method = 'aes-256-gcm' } },
    @{ Weight = 10; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'FILE_ENCRYPT';    Data = @{ file = 'payload.exe'; method = 'aes-256-gcm' } },
    @{ Weight = 10; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'FILE_DECRYPT';    Data = @{ file = 'payload.exe.enc' } },
    @{ Weight = 5;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'JOTTI_PARSE';     Data = @{ fud = $true; detections = 0; total = 72 } },
    @{ Weight = 5;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'JOTTI_CLEAR';       Data = @{} },
    @{ Weight = 15; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ENGINE_LOAD_START';   Data = @{} },
    @{ Weight = 15; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ENGINE_LOAD_COMPLETE';Data = @{} },
    @{ Weight = 10; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ENGINE_MENU_OPEN';    Data = @{ engine = 'irc-bot-generator' } },
    @{ Weight = 8;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ENGINE_EXECUTE';      Data = @{ engine = 'malware-analysis' } },
    @{ Weight = 6;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'BOT_GENERATE';        Data = @{ type = 'IRC'; format = 'exe'; ssl = $false } },
    @{ Weight = 6;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'BOT_GENERATE';        Data = @{ type = 'HTTP'; format = 'exe'; ssl = $true } },
    @{ Weight = 6;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'BOT_GENERATE';        Data = @{ type = 'TCP'; format = 'exe' } },
    @{ Weight = 6;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'BOT_GENERATE';        Data = @{ type = 'UDP'; format = 'exe' } },
    @{ Weight = 4;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ADVANCED_OP';         Data = @{ operation = 'BINARY_ANALYSIS' } },
    @{ Weight = 4;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ADVANCED_OP';         Data = @{ operation = 'NETWORK_SCAN' } },
    @{ Weight = 4;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ADVANCED_OP';         Data = @{ operation = 'STEGANOGRAPHY' } },
    @{ Weight = 4;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ADVANCED_OP';         Data = @{ operation = 'OBFUSCATE' } },
    @{ Weight = 10; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'STUB_GENERATE_START'; Data = @{ type = 'polymorphic'; encryption = 'aes-256-gcm' } },
    @{ Weight = 10; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'STUB_GENERATE_COMPLETE'; Data = @{ type = 'polymorphic'; outputSize = 4096 } },
    @{ Weight = 5;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'STUB_CONFIG_CLEAR';   Data = @{} },
    @{ Weight = 20; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'TAB_SWITCH';          Data = @{ tab = 'payloads' } },
    @{ Weight = 20; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'TAB_SWITCH';          Data = @{ tab = 'crypto' } },
    @{ Weight = 20; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'TAB_SWITCH';          Data = @{ tab = 'engines' } },
    @{ Weight = 20; Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'TAB_SWITCH';          Data = @{ tab = 'analysis' } },
    @{ Weight = 3;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'STUB_BATCH_GENERATE'; Data = @{ count = 5 } },
    @{ Weight = 3;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'STUB_BATCH_COMPLETE'; Data = @{ count = 5 } },
    @{ Weight = 3;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'STUB_USE';            Data = @{} },
    @{ Weight = 3;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'STUB_USE_SUCCESS';    Data = @{ stubId = 'stub-0x7a3f' } },
    @{ Weight = 2;  Layer = 'PANEL_ALTERATION:PAYLOAD_BUILDER'; Action = 'ENGINE_REGISTRY_DISPLAY'; Data = @{ count = 48 } }
)

# Build weighted pool
$WeightedPool = @()
foreach ($a in $Actions) {
    for ($i = 0; $i -lt $a.Weight; $i++) { $WeightedPool += $a }
}

function Send-Beacon($actionDef) {
    $beacon = @{
        origin      = 'RawrZ-Payload-Builder-SIM'
        timestamp   = [datetime]::UtcNow.ToString('o')
        layer       = $actionDef.Layer
        action      = $actionDef.Action
        panelName   = 'PAYLOAD_BUILDER'
        data        = $actionDef.Data
        sim         = $true
    }
    $json = $beacon | ConvertTo-Json -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $udp.Send($bytes, $bytes.Length, $endpoint) | Out-Null
}

$start = Get-Date
$emitted = 0
$duplicates = 0

Write-Host "[SIM] Starting Sovereign Beacon Simulator"
Write-Host "[SIM] Target: $UdpHost`:$UdpPort | Duration: ${DurationSeconds}s | Rate: ~${RateHz}Hz"
if ($BurstMode) { Write-Host "[SIM] BURST MODE: Irregular spike patterns enabled" }

while (((Get-Date) - $start).TotalSeconds -lt $DurationSeconds) {
    $action = $WeightedPool | Get-Random

    # Burst mode: occasionally rapid-fire the same action to test dedup
    if ($BurstMode -and (Get-Random -Maximum 100) -lt 10) {
        $burstCount = Get-Random -Minimum 3 -Maximum 8
        for ($b = 0; $b -lt $burstCount; $b++) {
            Send-Beacon $action
            $emitted++
            Start-Sleep -Milliseconds 10
        }
        Write-Host "[SIM] Burst: $($action.Action) x$burstCount" -ForegroundColor Magenta
    }
    else {
        Send-Beacon $action
        $emitted++
    }

    # Randomized interval to avoid robotic patterns
    $intervalMs = [math]::Round((1000 / $RateHz) + (Get-Random -Minimum -200 -Maximum 200))
    if ($intervalMs -lt 50) { $intervalMs = 50 }
    Start-Sleep -Milliseconds $intervalMs
}

$udp.Close()
$elapsed = ([datetime]::UtcNow - $start).TotalSeconds
Write-Host "`n[SIM] Complete. Emitted $emitted beacons in $([math]::Round($elapsed,1))s ($([math]::Round($emitted/$elapsed,1)) Hz avg)"
Write-Host "[SIM] Run .\SovereignReportGenerator.ps1 -Report to visualize."

# C:\RawrXD\SovereignRecovery\SovereignNtpClockValidator.ps1
# Layers: Layer 7 (Reliability / Timing Core)
# Purpose: Detects millisecond-level clock skew drift against decentralized pools without relying on systemic HTTP timing loops.

class SovereignNtpClient {
    [string]$NtpServer
    [int]$Port

    SovereignNtpClient([string]$Server) {
        $this.NtpServer = $Server
        $this.Port = 123
    }

    [int64] MeasureSystemDrift() {
        # Construct compact connectionless NTP query packet (48 bytes)
        $NtpData = New-Object byte[] 48
        $NtpData[0] = 0x1B # LI = 0 (no warning), VN = 3 (IPv4 only), Mode = 3 (Client)

        $UdpClient = [System.Net.Sockets.UdpClient]::new()
        $UdpClient.Client.ReceiveTimeout = 2500

        try {
            $UdpClient.Connect($this.NtpServer, $this.Port)
            [void]$UdpClient.Send($NtpData, $NtpData.Length)

            $RemoteIpEndPoint = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any, 0)
            $ReceivedBytes = $UdpClient.Receive([ref]$RemoteIpEndPoint)

            # Unpack transmit timestamp bytes (Seconds offset from 1900 format bounds)
            $IntPart = [BitConverter]::ToUInt32(@($ReceivedBytes[43], $ReceivedBytes[42], $ReceivedBytes[41], $ReceivedBytes[40]), 0)
            $FracPart = [BitConverter]::ToUInt32(@($ReceivedBytes[47], $ReceivedBytes[46], $ReceivedBytes[45], $ReceivedBytes[44]), 0)

            $Milliseconds = ($IntPart * 1000) + (($FracPart * 1000) / 0x100000000)
            $NetworkTime = ([DateTime]::new(1900, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).AddMilliseconds($Milliseconds)
            
            $SystemTime = [DateTime]::UtcNow
            $DeltaTicks = ($NetworkTime - $SystemTime).Ticks
            return [math]::Round($DeltaTicks / [TimeSpan]::TicksPerMillisecond)
        }
        catch {
            return -999999 # Execution anomaly fallback sentinel
        }
        finally {
            $UdpClient.Close()
        }
    }
}

function Sync-SovereignTimeSkew {
    # Reference high-accuracy decentralized stratum boundaries
    $Client = [SovereignNtpClient]::new("pool.ntp.org")
    $DriftMs = $Client.MeasureSystemDrift()

    $SkewMatrix = @{
        "DriftMs"   = $DriftMs
        "Timestamp" = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        "Action"    = "NONE"
    }

    if ($DriftMs -eq -999999) {
        $SkewMatrix["Status"] = "NETWORK_ISOLATED"
    } elseif ([math]::Abs($DriftMs) -gt 500) {
        $SkewMatrix["Status"] = "CRITICAL_SKEW_DETECTED"
        $SkewMatrix["Action"] = "RECALIBRATE_TIMING_BOUNDS"
    } else {
        $SkewMatrix["Status"] = "CHRONOS_SYNCHRONIZED"
    }

    return $SkewMatrix
}

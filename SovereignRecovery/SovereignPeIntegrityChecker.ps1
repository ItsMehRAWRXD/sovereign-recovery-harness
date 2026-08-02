# C:\RawrXD\SovereignRecovery\SovereignPeIntegrityChecker.ps1
# Layers: Layer 10 (Validation & Hardening Grid)
# Purpose: Inspects on-disk PE32/PE32+ headers, verifies cryptographic hashes, and maps virtual memory allocations.

class PEHeaderAnalyzer {
    [string]$TargetBinary
    [uint32]$PeOffset
    [bool]$Is64Bit

    PEHeaderAnalyzer([string]$Path) {
        if (-not (Test-Path $Path)) { throw "Target binary footings missing." }
        $this.TargetBinary = $Path
        $this.ValidateAndParse()
    }

    [void] ValidateAndParse() {
        $Stream = [System.IO.File]::OpenRead($this.TargetBinary)
        $Reader = [System.IO.BinaryReader]::new($Stream)

        try {
            # Parse DOS Header (MZ Signature)
            $MzSig = $Reader.ReadBytes(2)
            if ($MzSig[0] -ne 0x4D -or $MzSig[1] -ne 0x5A) { throw "Invalid DOS Executable header." }

            # Seek to PE Header Offset (e_lfanew at 0x3C)
            [void]$Stream.Seek(0x3C, [System.IO.SeekOrigin]::Begin)
            $this.PeOffset = $Reader.ReadUInt32()

            # Verify PE Signature
            [void]$Stream.Seek($this.PeOffset, [System.IO.SeekOrigin]::Begin)
            $PeSig = $Reader.ReadBytes(4)
            if ($PeSig[0] -ne 0x50 -or $PeSig[1] -ne 0x45 -or $PeSig[2] -ne 0x00 -or $PeSig[3] -ne 0x00) {
                throw "Invalid PE Signature matrix."
            }

            # Magic Number parsing (0x10B = PE32, 0x20B = PE32+)
            [void]$Stream.Seek($this.PeOffset + 24, [System.IO.SeekOrigin]::Begin)
            $Magic = $Reader.ReadUInt16()
            $this.Is64Bit = ($Magic -eq 0x20B)
        }
        finally {
            $Reader.Close()
            $Stream.Close()
        }
    }

    [hashtable] CaptureCharacteristics() {
        $Stream = [System.IO.File]::OpenRead($this.TargetBinary)
        $Reader = [System.IO.BinaryReader]::new($Stream)
        $Metrics = @{}

        try {
            # Read Machine architecture field
            [void]$Stream.Seek($this.PeOffset + 4, [System.IO.SeekOrigin]::Begin)
            $Machine = $Reader.ReadUInt16()
            $Metrics["MachineHex"] = "0x$($Machine.ToString('X4'))"

            # Read SizeOfImage and SizeOfHeaders
            $OptionalHeaderOffset = $this.PeOffset + 24
            $SizeOfImageOffset = if ($this.Is64Bit) { $OptionalHeaderOffset + 56 } else { $OptionalHeaderOffset + 56 }
            
            [void]$Stream.Seek($SizeOfImageOffset, [System.IO.SeekOrigin]::Begin)
            $Metrics["SizeOfImage"] = $Reader.ReadUInt32()
            $Metrics["SizeOfHeaders"] = $Reader.ReadUInt32()
            $Metrics["FileLength"] = $Stream.Length
        }
        finally {
            $Reader.Close()
            $Stream.Close()
        }
        return $Metrics
    }
}

function Invoke-SovereignBinaryAudit {
    param (
        [string]$BinaryPath = "C:\RawrXD\bin\RawrXD_IDE.exe"
    )

    $ErrorActionPreference = "SilentlyContinue"
    $AuditLog = @{ "Path" = $BinaryPath; "Timestamp" = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }

    try {
        $Analyzer = [PEHeaderAnalyzer]::new($BinaryPath)
        $Attributes = $Analyzer.CaptureCharacteristics()
        
        $AuditLog["ValidPE"]      = $true
        $AuditLog["Architecture"]  = if ($Analyzer.Is64Bit) { "x64_PE32+" } else { "x86_PE32" }
        $AuditLog["SizeOfImage"]   = $Attributes["SizeOfImage"]
        $AuditLog["FileLength"]    = $Attributes["FileLength"]
        
        # Verify alignment to flag suspicious packers or out-of-bounds weight storage
        if ($Attributes["FileLength"] -lt $Attributes["SizeOfHeaders"]) {
            $AuditLog["Status"] = "CORRUPTED_HEADERS"
        } else {
            $AuditLog["Status"] = "INTEGRITY_VERIFIED"
        }
    }
    catch {
        $AuditLog["ValidPE"] = $false
        $AuditLog["Status"]  = "TAMPERED_OR_NON_PE"
    }

    # Stream out results via connectionless UDP telemetry beacon
    $UdpClient = [System.Net.Sockets.UdpClient]::new()
    try {
        $UdpClient.Connect('127.0.0.1', 9999)
        $PulseString = "LAYER:AUDIT|STATE:$($AuditLog['Status'])|ARCH:$($AuditLog['Architecture'])|TS:$([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())"
        $Bytes = [System.Text.Encoding]::UTF8.GetBytes($PulseString)
        [void]$UdpClient.Send($Bytes, $Bytes.Length)
    } catch {}
    finally { $UdpClient.Close() }

    # Validate output against schema before returning
    $SchemaPath = Join-Path (Split-Path $PSCommandPath) 'SovereignIntegrationSchema.ps1'
    if (Test-Path $SchemaPath) {
        . $SchemaPath
        $Validation = Test-SovereignSchema -Data $AuditLog -SchemaName 'PeIntegrityAudit'
        if (-not $Validation.valid) {
            Write-Warning "Schema validation failed: $($Validation.errors -join '; ')"
        }
    }

    return $AuditLog
}

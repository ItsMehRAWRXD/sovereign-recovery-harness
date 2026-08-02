# C:\RawrXD\SovereignRecovery\SovereignProfileIntegration.ps1
# Layers: Layer 2 (Management & Configuration)
# Purpose: Mounts environmental abstractions, shell aliases, and automatic recovery hooks to terminal session initializations.

class SovereignProfileHook {
    [string]$ProfilePath

    SovereignProfileHook() {
        # Target current host user's absolute PowerShell console execution profile paths
        $this.ProfilePath = $global:PROFILE.CurrentUserAllHosts
    }

    [void] Inject() {
        $TargetDir = Split-Path -Parent $this.ProfilePath
        if (-not (Test-Path $TargetDir)) {
            New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
        }

        $AliasBlock = @'

# --- Sovereign Framework Execution Mappings ---
if (-not (Get-Variable -Name "SOVEREIGN_INITIALIZED" -ErrorAction SilentlyContinue)) {
    $env:RAWRXD_STREAMER_ACTIVE = "TRUE"
    Set-Alias -Name rxstream -Value "C:\RawrXD\SovereignRecovery\SovereignSwarmOrchestrator.ps1" -Description "Sovereign Node Orchestration Engine"
    Set-Alias -Name rxaudit  -Value "C:\RawrXD\SovereignRecovery\SovereignPeIntegrityChecker.ps1" -Description "Sovereign Structural Audit Engine"
    $global:SOVEREIGN_INITIALIZED = $true
}
'@

        if (Test-Path $this.ProfilePath) {
            $ExistingContent = Get-Content -Path $this.ProfilePath -Raw
            if ($ExistingContent -notmatch "SOVEREIGN_INITIALIZED") {
                Add-Content -Path $this.ProfilePath -Value $AliasBlock
                Write-Output "[PROFILE] Environment entry hooks successfully appended."
            }
        } else {
            New-Item -ItemType File -Path $this.ProfilePath -Force | Out-Null
            Set-Content -Path $this.ProfilePath -Value $AliasBlock
            Write-Output "[PROFILE] Global session script created and mapped."
        }
    }
}

function Initialize-SovereignShellEnvironment {
    $Hook = [SovereignProfileHook]::new()
    $Hook.Inject()
}

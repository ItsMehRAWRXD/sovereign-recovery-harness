# C:\RawrXD\SovereignRecovery\SovereignServiceWrapper.ps1
# Layers: Layer 1 (Entry & Execution Points)
# Purpose: Wraps and pins background monitoring threads into persistent Windows Service structures natively.

class SovereignServiceEngine {
    [string]$ServiceName
    [string]$EngineScript
    [string]$ManagedAccount
    [string]$ManagedPassword

    SovereignServiceEngine([string]$Name, [string]$ScriptPath) {
        $this.ServiceName = $Name
        $this.EngineScript = $ScriptPath
        $this.ManagedAccount = "NT AUTHORITY\SYSTEM"
        $this.ManagedPassword = ""
    }

    [void] EnforceInstallation() {
        $ServiceExists = Get-Service -Name $this.ServiceName -ErrorAction SilentlyContinue
        if (-not $ServiceExists) {
            $BinaryPath = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$($this.EngineScript)`""
            
            $ServiceParams = @{
                Name           = $this.ServiceName
                BinaryPathName = $BinaryPath
                DisplayName    = "Sovereign Process Guardian Node"
                StartupType    = "Automatic"
                Description    = "Orchestrates zero-weight monitoring and out-of-band beacon signaling."
            }

            if ($this.ManagedAccount -ne "NT AUTHORITY\SYSTEM") {
                $SecurePassword = ConvertTo-SecureString $this.ManagedPassword -AsPlainText -Force
                $Credential = New-Object System.Management.Automation.PSCredential($this.ManagedAccount, $SecurePassword)
                $ServiceParams['Credential'] = $Credential
            }

            New-Service @ServiceParams
            Write-Output "[SERVICE] Registered $this.ServiceName footprint successfully."
        }
    }

    [void] DispatchState([string]$DesiredState) {
        $Control = Get-Service -Name $this.ServiceName -ErrorAction SilentlyContinue
        if ($Control) {
            if ($DesiredState -eq "START" -and $Control.Status -ne "Running") {
                Start-Service -Name $this.ServiceName
            } elseif ($DesiredState -eq "STOP" -and $Control.Status -eq "Running") {
                Stop-Service -Name $this.ServiceName
            }
        }
    }
}

function Register-SovereignBackgroundDaemon {
    param (
        [string]$CommandAction = "START",
        [string]$ManagedAccount = "NT AUTHORITY\SYSTEM",
        [string]$ManagedPassword = ""
    )
    $Wrapper = [SovereignServiceEngine]::new("SovereignProcessGuardianService", "C:\RawrXD\SovereignRecovery\SovereignProcessGuardian.ps1")
    $Wrapper.ManagedAccount = $ManagedAccount
    $Wrapper.ManagedPassword = $ManagedPassword
    $Wrapper.EnforceInstallation()
    $Wrapper.DispatchState($CommandAction)
}

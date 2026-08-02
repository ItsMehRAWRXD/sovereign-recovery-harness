# C:\RawrXD\SovereignRecovery\SovereignWmiEventConsumer.ps1
# Layers: Layer 6 (Security / Integrity Triggers)
# Purpose: Registers permanent WMI event bindings to auto-trigger SovereignPeIntegrityChecker.ps1 on .exe creation or modification.

class SovereignWmiEventConsumer {
    [string]$Namespace
    [string]$QueryLanguage
    [string]$TargetScript
    [string]$ConsumerName
    [string]$FilterName

    SovereignWmiEventConsumer() {
        $this.Namespace = "root\subscription"
        $this.QueryLanguage = "WQL"
        $this.TargetScript = "C:\RawrXD\SovereignRecovery\SovereignPeIntegrityChecker.ps1"
        $this.ConsumerName = "SovereignPeIntegrityConsumer"
        $this.FilterName = "SovereignPeModificationFilter"
    }

    [void] RegisterEventBinding() {
        $FilterQ = 'Name=' + [char]39 + $this.FilterName + [char]39
        $ConsumerQ = 'Name=' + [char]39 + $this.ConsumerName + [char]39
        $ExistingFilter = Get-WmiObject -Namespace $this.Namespace -Class __EventFilter -Filter $FilterQ -ErrorAction SilentlyContinue
        $ExistingConsumer = Get-WmiObject -Namespace $this.Namespace -Class CommandLineEventConsumer -Filter $ConsumerQ -ErrorAction SilentlyContinue
        $AllBindings = Get-WmiObject -Namespace $this.Namespace -Class __FilterToConsumerBinding -ErrorAction SilentlyContinue
        $ExistingBinding = $AllBindings | Where-Object { $_.Filter -match $this.FilterName }

        if ($ExistingBinding) {
            Write-Output 'WMI Event binding already registered. Skipping creation.'
            return
        }

        if (-not $ExistingFilter) {
            $Query = "SELECT * FROM __InstanceModificationEvent WITHIN 5 WHERE TargetInstance ISA 'CIM_DataFile' AND TargetInstance.Extension = 'exe' AND (TargetInstance.LastModified > PreviousInstance.LastModified OR PreviousInstance IS NULL)"
            $FilterPath = Set-WmiInstance -Namespace $this.Namespace -Class __EventFilter -Arguments @{
                Name = $this.FilterName
                EventNamespace = "root\cimv2"
                QueryLanguage = $this.QueryLanguage
                Query = $Query
            }
            Write-Output ('Event filter ' + $this.FilterName + ' registered.')
        }

        if (-not $ExistingConsumer) {
            $CommandLineTemplate = 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File ' + [char]34 + $this.TargetScript + [char]34 + ' -TargetPath %TargetInstance.Name%'
            $ConsumerPath = Set-WmiInstance -Namespace $this.Namespace -Class CommandLineEventConsumer -Arguments @{
                Name = $this.ConsumerName
                CommandLineTemplate = $CommandLineTemplate
                RunInteractively = $false
            }
            Write-Output ('CommandLine consumer ' + $this.ConsumerName + ' registered.')
        }

        $FilterQ = 'Name=' + [char]39 + $this.FilterName + [char]39
        $ConsumerQ = 'Name=' + [char]39 + $this.ConsumerName + [char]39
        $FilterObj = Get-WmiObject -Namespace $this.Namespace -Class __EventFilter -Filter $FilterQ
        $ConsumerObj = Get-WmiObject -Namespace $this.Namespace -Class CommandLineEventConsumer -Filter $ConsumerQ

        Set-WmiInstance -Namespace $this.Namespace -Class __FilterToConsumerBinding -Arguments @{
            Filter = $FilterObj
            Consumer = $ConsumerObj
        }
        Write-Output 'Filter to consumer binding established. PE integrity checks will trigger on .exe modifications.'
    }

    [void] RemoveEventBinding() {
        $AllBindings = Get-WmiObject -Namespace $this.Namespace -Class __FilterToConsumerBinding -ErrorAction SilentlyContinue
        $AllBindings | Where-Object { $_.Filter -match $this.FilterName } | Remove-WmiObject
        $ConsumerQ = 'Name=' + [char]39 + $this.ConsumerName + [char]39
        $FilterQ = 'Name=' + [char]39 + $this.FilterName + [char]39
        Get-WmiObject -Namespace $this.Namespace -Class CommandLineEventConsumer -Filter $ConsumerQ -ErrorAction SilentlyContinue | Remove-WmiObject
        Get-WmiObject -Namespace $this.Namespace -Class __EventFilter -Filter $FilterQ -ErrorAction SilentlyContinue | Remove-WmiObject
        Write-Output 'All event bindings, consumers, and filters removed.'
    }
}

function Register-SovereignPeIntegrityTrigger {
    $Consumer = [SovereignWmiEventConsumer]::new()
    $Consumer.RegisterEventBinding()
}

function Unregister-SovereignPeIntegrityTrigger {
    $Consumer = [SovereignWmiEventConsumer]::new()
    $Consumer.RemoveEventBinding()
}

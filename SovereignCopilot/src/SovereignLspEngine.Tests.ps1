Describe "Sovereign LSP Core Engine Autonomy & Integrity Validation" {
    
    . "C:\RawrXD\SovereignCopilot\src\SovereignLspEngine.ps1"

    Context "Syntactic Self-Healing Analysis" {
        It "Should programmatically close an unterminated single quote string" {
            $BrokenBuffer = "Write-Host 'Leaking string test"
            $HealedResult = Invoke-SovereignLspEngine -RawCodeBuffer $BrokenBuffer
            $HealedResult.EndsWith("'") | Should Be $true
        }

        It "Should automatically balance deeply nested unclosed block braces" {
            $BrokenBuffer = "if (`$true) { Write-Host 'Testing'; if (`$true) { Write-Host 'Nested'"
            $HealedResult = Invoke-SovereignLspEngine -RawCodeBuffer $BrokenBuffer
            $OpenBraces = ($HealedResult.ToCharArray() | Where-Object { $_ -eq "{" }).Count
            $CloseBraces = ($HealedResult.ToCharArray() | Where-Object { $_ -eq "}" }).Count
            $OpenBraces | Should Be $CloseBraces
        }
    }

    Context "Abstract Syntax Tree Security Gates" {
        It "Should instantly drop and block high-risk system commands" {
            $MaliciousBuffer = "format-volume -DriveLetter C"
            $Result = Invoke-SovereignLspEngine -RawCodeBuffer $MaliciousBuffer
            $Result | Should BeNullOrEmpty
        }
    }

    Context "Runspace State Isolation" {
        It "Should execute scripts without leaking variables to the parent shell context" {
            $ScriptBuffer = "`$GlobalLeakTestToken = 'LeakFailed'"
            $null = Invoke-SovereignLspEngine -RawCodeBuffer $ScriptBuffer
            $GlobalLeakTestToken | Should BeNullOrEmpty
        }
    }
}

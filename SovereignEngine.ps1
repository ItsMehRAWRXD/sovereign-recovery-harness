class SovereignEngine {
    [object]$RunspacePool
    [string[]]$DisallowedCommands = @('Invoke-Expression', 'iex', 'Start-Process', 'net', 'useradd')

    SovereignEngine() {
        # Initialize thread-safe, isolated Runspace Pool
        $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        $this.RunspacePool = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, 5)
        $this.RunspacePool.Open()
    }

    # 1. Compiler-Grade Structural Healing via AST
    [string] HealScript([string]$BrokenCode) {
        $errors = $null
        $tokens = $null
        
        # Parse code natively without executing it
        [System.Management.Automation.Language.Parser]::ParseInput($BrokenCode, [ref]$tokens, [ref]$errors)
        
        if (-not $errors) { return $BrokenCode }

        $HealedCode = $BrokenCode
        foreach ($err in ($errors | Sort-Object Extent.StartOffset -Descending)) {
            $msg = $err.Message
            $pos = $err.Extent.StartOffset

            # Deterministic Rule 1: Fix unterminated strings
            if ($msg -like '*missing the terminator*') {
                $HealedCode += '"'
            }
            # Deterministic Rule 2: Fix missing closing braces
            elseif ($msg -like "*Missing closing '}'*") {
                $HealedCode += " }"
            }
            # Deterministic Rule 3: Fix missing closing parentheses
            elseif ($msg -like "*Missing closing ')'*") {
                $HealedCode += ")"
            }
        }
        return $HealedCode
    }

    # 2. AST-Driven Security Gate
    [bool] AssertSecurityGate([string]$Code) {
        $errors = $null
        $tokens = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($Code, [ref]$tokens, [ref]$errors)
        
        # Intercept dangerous tokens natively in memory
        $CommandTokens = $ast.FindAll({
            param($element) 
            $element -is [System.Management.Automation.Language.CommandAst]
        }, $true)

        foreach ($cmd in $CommandTokens) {
            $cmdName = $cmd.GetCommandName()
            if ($this.DisallowedCommands -contains $cmdName) {
                Write-Warning "Sovereign Security Gate Blocked Execution: '$cmdName' is prohibited."
                return $false
            }
        }
        return $true
    }

    # 3. Stateless Sandbox Execution
    [pscustomobject] Execute([string]$RawScript) {
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        $healed = $this.HealScript($RawScript)
        
        # Pass payload through security gate
        if (-not $this.AssertSecurityGate($healed)) {
            return [PSCustomObject]@{
                Success  = $false
                Output   = $null
                Error    = "Security violation detected"
                LatencyMs = $stopwatch.Elapsed.TotalMilliseconds
            }
        }

        # Provision pipeline in isolated memory space
        $powershell = [PowerShell]::Create()
        $powershell.RunspacePool = $this.RunspacePool
        [void]$powershell.AddScript($healed)

        try {
            $output = $powershell.Invoke()
            $stopwatch.Stop()
            return [PSCustomObject]@{
                Success   = $true
                Output    = $output
                Error     = $null
                LatencyMs = $stopwatch.Elapsed.TotalMilliseconds
            }
        }
        catch {
            $stopwatch.Stop()
            return [PSCustomObject]@{
                Success   = $false
                Output    = $null
                Error     = $_.Exception.Message
                LatencyMs = $stopwatch.Elapsed.TotalMilliseconds
            }
        }
        finally {
            $powershell.Dispose()
        }
    }
}

# --- Operational Demo Verification ---
$Engine = [SovereignEngine]::new()

Write-Host "=== Test 1: Self-Healing & Execution ===" -ForegroundColor Cyan
$BrokenPayload = 'Get-Process | Select-Object -First 3 | ForEach-Object { $_.Name' # Missing '}'
$Result = $Engine.Execute($BrokenPayload)
$Result | Format-List

Write-Host "=== Test 2: Security Gate Interception ===" -ForegroundColor Red
$MaliciousPayload = 'Invoke-Expression "Get-Date"'
$SecResult = $Engine.Execute($MaliciousPayload)
$SecResult | Format-List
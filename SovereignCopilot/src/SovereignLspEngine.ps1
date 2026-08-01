function Get-WorkspaceSyntaxAST {
    param ([string]$CodeFileContent)
    $Tokens = $null; $Errors = $null
    $AST = [System.Management.Automation.Language.Parser]::ParseInput($CodeFileContent, [ref]$Tokens, [ref]$Errors)
    return [PSCustomObject]@{ AST = $AST; Tokens = $Tokens; Errors = $Errors }
}

function Invoke-SovereignLspEngine {
    param (
        [string]$TargetScriptPath,
        [string]$RawCodeBuffer
    )
    if ([string]::IsNullOrWhiteSpace($RawCodeBuffer)) { return }
    $Analysis = Get-WorkspaceSyntaxAST -CodeFileContent $RawCodeBuffer
    $AST = $Analysis.AST
    $Errors = $Analysis.Errors
    $CommandTokens = $AST.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true)
    foreach ($Cmd in $CommandTokens) {
        $CmdName = $Cmd.GetCommandName()
        if ($CmdName -in @("format-volume", "Stop-Computer", "Clear-History")) {
            Write-Warning "[SECURITY_GATE] Malicious structural command blocked: $CmdName"
            return
        }
    }
    $Buffer = $RawCodeBuffer.Trim()
    if ($Errors.Count -gt 0) {
        foreach ($Err in $Errors) {
            $Msg = $Err.Message
            if ($Msg -like "*Missing closing '*") { $Buffer += "'" }
            if ($Msg -like "*Missing closing `"*") { $Buffer += '"' }
            if ($Msg -like "*Missing closing ')'*") { $Buffer += ")" }
        }
    }
    $Stack = [System.Collections.Generic.Stack[char]]::new()
    foreach ($C in $Buffer.ToCharArray()) { 
        if ($C -eq "{") { $Stack.Push("}") }
        if ($C -eq "}") { if ($Stack.Count -gt 0) { [void]$Stack.Pop() } }
    }
    while ($Stack.Count -gt 0) { $Buffer += "`n" + $Stack.Pop() }
    $InitialState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $Runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($InitialState)
    try {
        $Runspace.Open()
        $PowerShell = [PowerShell]::Create()
        $PowerShell.Runspace = $Runspace
        [void]$PowerShell.AddScript($Buffer)
        $PipelineOutput = $PowerShell.Invoke()
        if ($TargetScriptPath) {
            $Buffer | Out-File -FilePath $TargetScriptPath -Encoding utf8 -Force
        }
        return $Buffer
    } catch {
        # Trap transient parse strings safely
    } finally {
        if ($Runspace) { $Runspace.Close(); $Runspace.Dispose() }
    }
}

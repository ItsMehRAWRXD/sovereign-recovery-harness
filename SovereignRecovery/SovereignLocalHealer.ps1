#Requires -Version 7.0
param([string]$ScriptPath)

function Repair-SovereignScript {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return @{ success = $false; error = 'Path not found' } }
    $original = [System.IO.File]::ReadAllText($Path)
    $healed = $original
    $changes = @()
    $open = ($healed -split '\{' ).Count - 1
    $close = ($healed -split '\}' ).Count - 1
    if ($open -gt $close) {
        $healed += "`n" + ('}' * ($open - $close))
        $changes += "Added $($open - $close) missing closing brace(s)"
    }
    $healed = $healed -replace ' +\r?\n', "`n"
    $changes += 'Trimmed trailing whitespace'
    $healed = $healed -replace 'catch\s*\{\s*\}', 'catch { Write-Warning "Empty catch at line $((Get-PSCallStack)[0].ScriptLineNumber)" }'
    $changes += 'Replaced empty catch blocks'
    $healed = $healed -replace 'function\s+(\w+)-', {
        $verb = $matches[1]
        $approved = @('Get','Set','Add','Remove','New','Start','Stop','Invoke','Write','Read','Test','Convert','Import','Export','Update','Clear','Out','Format','Select','Where','ForEach','Measure','Group','Sort','Tee','Trace','Debug','Wait','Show','Hide','Join','Split','Compress','Expand','Initialize','Install','Uninstall','Register','Unregister','Enable','Disable','Restart','Resume','Suspend','Confirm','Approve','Deny','Limit','Repair','Restore','Sync','Unlock','Lock','Connect','Disconnect','Enter','Exit','Move','Copy','Rename','Reset','Search','Find','Open','Close','Pop','Push','Redo','Undo','Watch','Publish','Save','Send','Receive','Submit','Dismount','Mount')
        if ($verb -notin $approved) { "function Repair-$verb-" } else { $matches[0] }
    }
    $changes += 'Normalized unapproved verbs'
    $backup = "$Path.healed.bak"
    [System.IO.File]::WriteAllText($backup, $original)
    [System.IO.File]::WriteAllText($Path, $healed)
    return @{
        success = $true
        path = $Path
        backup = $backup
        changes = $changes
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
}

if ($ScriptPath) { Repair-SovereignScript -Path $ScriptPath }

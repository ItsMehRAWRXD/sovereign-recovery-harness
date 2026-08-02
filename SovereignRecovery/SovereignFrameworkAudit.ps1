# C:\RawrXD\SovereignRecovery\SovereignFrameworkAudit.ps1
# Layers: Layer 10 (Validation & Hardening Grid)
# Purpose: Parses and tests every script file within the framework path to catch missing brackets or formatting anomalies.

function Invoke-SovereignFrameworkAudit {
    $TargetDir = "C:\RawrXD\SovereignRecovery"
    $Scripts = Get-ChildItem -Path $TargetDir -Filter "*.ps1" -ErrorAction SilentlyContinue
    
    $AuditResults = @{
        "TotalAudited" = $Scripts.Count
        "Passed"       = 0
        "Failed"       = 0
        "Errors"       = @()
    }

    foreach ($Script in $Scripts) {
        try {
            # Check script blocks for syntax tokens without launching standard execution
            $Errors = $null
            [void][ScriptBlock]::Create((Get-Content -Path $Script.FullName -Raw))
            $AuditResults["Passed"]++
        }
        catch {
            $AuditResults["Failed"]++
            $AuditResults["Errors"] += @{
                "File"  = $Script.Name
                "Error" = $_.Exception.Message
            }
        }
    }
    return $AuditResults
}

function Invoke-SovereignCrossLayerDependencyAudit {
    $TargetDir = "C:\RawrXD\SovereignRecovery"
    $Scripts = Get-ChildItem -Path $TargetDir -Filter "*.ps1" -ErrorAction SilentlyContinue
    
    $LayerMap = @{
        "Layer1" = @("Entry", "Execution")
        "Layer2" = @("Management", "Configuration")
        "Layer3" = @("Execution", "Dispatch")
        "Layer4" = @("Resilience", "Recovery")
        "Layer5" = @("Data", "Persistence")
        "Layer6" = @("Security", "Integrity")
        "Layer7" = @("Reliability", "Timing")
        "Layer8" = @("Coordination", "Swarm")
        "Layer9" = @("Observability", "Telemetry")
        "Layer10" = @("Validation", "Hardening")
    }

    $DependencyGraph = @{
        "Nodes" = @()
        "Edges" = @()
        "Orphans" = @()
        "CrossLayerCalls" = @()
    }

    foreach ($Script in $Scripts) {
        $Content = Get-Content -Path $Script.FullName -Raw
        $Node = @{
            "File" = $Script.Name
            "DeclaredLayers" = @()
            "ReferencedFiles" = @()
            "ReferencedLayers" = @()
        }

        # Parse declared layers from header comments
        foreach ($Key in $LayerMap.Keys) {
            $Patterns = $LayerMap[$Key]
            foreach ($Pattern in $Patterns) {
                if ($Content -match "Layer.*$Pattern" -or $Content -match "Layers:.*$Pattern") {
                    $Node["DeclaredLayers"] += $Key
                    break
                }
            }
        }

        # Parse file references
        $FileRefs = [regex]::Matches($Content, 'Sovereign\w+\.ps1')
        foreach ($Match in $FileRefs) {
            $RefFile = $Match.Value
            if ($RefFile -ne $Script.Name -and $RefFile -notin $Node["ReferencedFiles"]) {
                $Node["ReferencedFiles"] += $RefFile
            }
        }

        # Resolve layer references from file names
        foreach ($RefFile in $Node["ReferencedFiles"]) {
            $RefPath = Join-Path $TargetDir $RefFile
            if (Test-Path $RefPath) {
                $RefContent = Get-Content -Path $RefPath -Raw
                foreach ($Key in $LayerMap.Keys) {
                    $Patterns = $LayerMap[$Key]
                    foreach ($Pattern in $Patterns) {
                        if ($RefContent -match "Layer.*$Pattern" -or $RefContent -match "Layers:.*$Pattern") {
                            if ($Key -notin $Node["ReferencedLayers"]) {
                                $Node["ReferencedLayers"] += $Key
                            }
                            break
                        }
                    }
                }
            }
        }

        # Detect cross-layer calls
        foreach ($RefLayer in $Node["ReferencedLayers"]) {
            foreach ($OwnLayer in $Node["DeclaredLayers"]) {
                if ($RefLayer -ne $OwnLayer) {
                    $DependencyGraph["CrossLayerCalls"] += @{
                        "From" = $Script.Name
                        "FromLayer" = $OwnLayer
                        "ToLayer" = $RefLayer
                    }
                }
            }
        }

        if ($Node["DeclaredLayers"].Count -eq 0 -and $Node["ReferencedFiles"].Count -eq 0) {
            $DependencyGraph["Orphans"] += $Script.Name
        }

        $DependencyGraph["Nodes"] += $Node
    }

    # Build edge list
    foreach ($Node in $DependencyGraph["Nodes"]) {
        foreach ($RefFile in $Node["ReferencedFiles"]) {
            $DependencyGraph["Edges"] += @{
                "From" = $Node["File"]
                "To" = $RefFile
            }
        }
    }

    return $DependencyGraph
}

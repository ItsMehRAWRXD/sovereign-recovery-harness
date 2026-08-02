#Requires -Version 7.0
param([int]$Port = 8080, [string]$RootPath = $PSScriptRoot)

$script:Listener = $null
$script:Running = $true
$script:LogPath = Join-Path $RootPath 'logs'
if (-not (Test-Path $script:LogPath)) { New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null }

function Write-BackendLog {
    param([string]$Level, [string]$Message)
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
    $line | Add-Content -Path (Join-Path $script:LogPath 'backend.log')
}

function Send-Response {
    param([System.Net.HttpListenerResponse]$Response, [string]$Body, [int]$Status = 200)
    $Response.StatusCode = $Status
    $Response.ContentType = 'application/json'
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.OutputStream.Close()
}

function Start-SovereignBackend {
    $script:Listener = New-Object System.Net.HttpListener
    $script:Listener.Prefixes.Add("http://+:$Port/")
    try {
        $script:Listener.Start()
        Write-BackendLog -Level INFO -Message "Backend started on port $Port"
    } catch {
        Write-BackendLog -Level ERROR -Message "Failed to start listener: $($_.Exception.Message)"
        return
    }
    while ($script:Running -and $script:Listener.IsListening) {
        try {
            $ctx = $script:Listener.GetContext()
            $req = $ctx.Request
            $res = $ctx.Response
            $path = $req.Url.AbsolutePath
            $method = $req.HttpMethod
            Write-BackendLog -Level INFO -Message "$method $path from $($req.RemoteEndPoint)"
            switch ($path) {
                '/status' {
                    $body = @{ message = 'Server Alive'; success = $true; port = $Port; timestamp = [DateTime]::UtcNow.ToString('o') } | ConvertTo-Json -Compress
                    Send-Response -Response $res -Body $body -Status 200
                }
                '/telemetry' {
                    if ($method -eq 'POST') {
                        $reader = New-Object System.IO.StreamReader($req.InputStream)
                        $rawPayload = $reader.ReadToEnd()
                        $reader.Close()
                        try {
                            $payload = $rawPayload | ConvertFrom-Json
                            # Schema validation for telemetry
                            $SchemaPath = Join-Path $RootPath 'SovereignIntegrationSchema.ps1'
                            $Validation = @{ valid = $true }
                            if (Test-Path $SchemaPath) {
                                . $SchemaPath
                                $Validation = Test-SovereignSchema -Data $payload -SchemaName 'ServerBackendTelemetry'
                            }
                            if (-not $Validation.valid) {
                                Send-Response -Response $res -Body ('{"success":false,"error":"Schema validation failed","details":' + ($Validation.errors | ConvertTo-Json -Compress) + '}') -Status 422
                            } else {
                                $fname = "tel_$(Get-Date -Format 'yyyyMMddHHmmss')_$([Guid]::NewGuid().ToString('N').Substring(0,8)).json"
                                $payload | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $RootPath 'siem' $fname)
                                Send-Response -Response $res -Body '{"success":true,"validated":true}' -Status 200
                            }
                        } catch {
                            Send-Response -Response $res -Body ('{"success":false,"error":"Invalid JSON","detail":"' + $_.Exception.Message + '"}') -Status 400
                        }
                    } else {
                        Send-Response -Response $res -Body '{"error":"Method not allowed"}' -Status 405
                    }
                }
                '/stack' {
                    $pidVal = if ($req.QueryString['pid']) { [int]$req.QueryString['pid'] } else { $PID }
                    try {
                        $proc = Get-Process -Id $pidVal -ErrorAction Stop
                        $threads = $proc.Threads | Select-Object -First 10 | ForEach-Object {
                            @{ Id = $_.Id; State = $_.ThreadState.ToString(); WaitReason = if ($_.WaitReason) { $_.WaitReason.ToString() } else { $null } }
                        }
                        $stack = @{
                            pid = $pidVal
                            name = $proc.ProcessName
                            threads = $threads
                            modules = ($proc.Modules | Select-Object -First 5 | ForEach-Object { $_.ModuleName })
                            timestamp = [DateTime]::UtcNow.ToString('o')
                        } | ConvertTo-Json -Depth 5
                    } catch {
                        $stack = @{ pid = $pidVal; error = $_.Exception.Message; timestamp = [DateTime]::UtcNow.ToString('o') } | ConvertTo-Json
                    }
                    Send-Response -Response $res -Body $stack -Status 200
                }
                '/heal' {
                    $file = $req.QueryString['file']
                    if ($file -and (Test-Path $file)) {
                        $backupDir = Join-Path $RootPath 'heal_backups'
                        if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
                        $backupName = "$(Split-Path $file -Leaf)_$([DateTime]::UtcNow.ToString('yyyyMMddHHmmss')).bak"
                        $backupPath = Join-Path $backupDir $backupName
                        try {
                            Copy-Item $file $backupPath -Force
                            $content = Get-Content $file -Raw
                            $healedContent = $content -replace "`r`n", "`n"
                            if ($healedContent -match '^\s*\{') {
                                try { $null = $healedContent | ConvertFrom-Json } catch {
                                    $healedContent = $healedContent -replace ',\s*\}', '}' -replace ',\s*\]', ']'
                                }
                            }
                            Set-Content -Path $file -Value $healedContent -Encoding UTF8 -Force
                            $healed = @{ file = $file; healed = $true; backup = $backupPath; timestamp = [DateTime]::UtcNow.ToString('o') } | ConvertTo-Json
                            Send-Response -Response $res -Body $healed -Status 200
                        } catch {
                            Send-Response -Response $res -Body ('{"error":"' + $_.Exception.Message + '"}') -Status 500
                        }
                    } else {
                        Send-Response -Response $res -Body '{"error":"Missing or invalid file parameter"}' -Status 400
                    }
                }
                '/swarm' {
                    $swarmRoot = Join-Path $RootPath 'swarm_nodes'
                    $discoveredNodes = @()
                    if (Test-Path $swarmRoot) {
                        foreach ($nodeFile in (Get-ChildItem $swarmRoot -Filter '*.json' -ErrorAction SilentlyContinue)) {
                            try {
                                $nodeData = Get-Content $nodeFile.FullName -Raw | ConvertFrom-Json
                                $discoveredNodes += @{ name = $nodeData.name; address = $nodeData.address; health = $nodeData.health; lastSeen = $nodeData.lastSeen }
                            } catch {}
                        }
                    }
                    if ($discoveredNodes.Count -eq 0) {
                        $discoveredNodes += @{ name = $env:COMPUTERNAME; address = '127.0.0.1'; health = 'healthy'; lastSeen = [DateTime]::UtcNow.ToString('o') }
                    }
                    $body = @{ nodes = $discoveredNodes; status = 'active'; timestamp = [DateTime]::UtcNow.ToString('o') } | ConvertTo-Json -Compress
                    Send-Response -Response $res -Body $body -Status 200
                }
                default {
                    Send-Response -Response $res -Body '{"error":"Not found"}' -Status 404
                }
            }
        } catch [System.ObjectDisposedException] {
            Write-BackendLog -Level WARN -Message "Listener disposed"
            break
        } catch [System.InvalidOperationException] {
            Write-BackendLog -Level WARN -Message "Listener invalid operation"
            break
        } catch {
            Write-BackendLog -Level ERROR -Message "Request error: $($_.Exception.Message)"
        }
    }
}

function Stop-SovereignBackend {
    $script:Running = $false
    if ($script:Listener -and $script:Listener.IsListening) {
        $script:Listener.Stop()
        $script:Listener.Close()
    }
    Write-BackendLog -Level INFO -Message "Backend stopped"
}

Start-SovereignBackend

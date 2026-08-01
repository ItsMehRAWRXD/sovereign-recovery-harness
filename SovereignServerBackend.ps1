$Listener = New-Object System.Net.HttpListener
$Listener.Prefixes.Add("http://localhost:8080/")
try { $Listener.Start() } catch { return }
try {
    while ($Listener.IsListening) {
        try { $Context = $Listener.GetContext() }
        catch [System.ObjectDisposedException] { break }
        catch [System.InvalidOperationException] { break }
        catch { if (-not $Listener.IsListening) { break }; continue }
        if ($null -eq $Context) { continue }
        $Request = $Context.Request; $Response = $Context.Response
        try {
            $Response.StatusCode = 200
            $Response.ContentType = "application/json"
            $Response.Headers.Add("Access-Control-Allow-Origin", "*")
            if ($Request.HttpMethod -eq "OPTIONS") { $Response.StatusCode = 204; continue }
            $Body = @{ success = $true; message = "Server Alive"; time = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") } | ConvertTo-Json -Compress
            $Bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
            $Response.ContentLength64 = $Bytes.Length
            $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
        } catch {}
        finally { if ($Response) { try { $Response.OutputStream.Close() } catch {} } }
    }
} finally { if ($Listener) { try { $Listener.Close() } catch {} } }

#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Metrics Exporter - Prometheus-compatible metrics endpoint.
.DESCRIPTION
    Serves aggregated metrics in Prometheus text format over
    HttpListener for external monitoring systems to scrape.
#>
param(
    [string]$ListenUri   = 'http://localhost:9090/metrics',
    [string]$MetricsPath = 'C:\RawrXD\SovereignRecovery\metrics_rollup.jsonl'
)

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($ListenUri)
try {
    $listener.Start()
    Write-Host "[EXPORTER] Metrics on $ListenUri"
} catch {
    Write-Error "Failed to start exporter: $($_.Exception.Message)"
    exit 1
}

function Get-PrometheusMetrics {
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# HELP sovereign_cpu_percent CPU usage percentage')
    $lines.Add('# TYPE sovereign_cpu_percent gauge')
    if (Test-Path $MetricsPath) {
        Get-Content $MetricsPath | Select-Object -Last 10 | ForEach-Object {
            try {
                $pt = $_ | ConvertFrom-Json
                $lines.Add("sovereign_{0}_avg{{metric=`"{1}`"}} {2}" -f $pt.metric,$pt.metric,([math]::Round($pt.avg,2) -as [string]))
                $lines.Add("sovereign_{0}_max{{metric=`"{1}`"}} {2}" -f $pt.metric,$pt.metric,([math]::Round($pt.max,2) -as [string]))
            } catch {}
        }
    }
    $lines.Add('# HELP sovereign_up Framework availability')
    $lines.Add('# TYPE sovereign_up gauge')
    $lines.Add('sovereign_up 1')
    return $lines -join "`n"
}

while ($listener.IsListening) {
    try {
        $ctx = $listener.GetContext()
        $res = $ctx.Response
        $body = Get-PrometheusMetrics
        $buf = [System.Text.Encoding]::UTF8.GetBytes($body)
        $res.ContentType = 'text/plain; version=0.0.4'
        $res.ContentLength64 = $buf.Length
        $res.OutputStream.Write($buf,0,$buf.Length)
        $res.OutputStream.Close()
    } catch [System.ObjectDisposedException] {
        break
    } catch {
        Write-Warning "[EXPORTER] Error: $($_.Exception.Message)"
    }
}
$listener.Close()

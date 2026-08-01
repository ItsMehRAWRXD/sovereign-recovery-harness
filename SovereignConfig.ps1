Write-Host "`n[CONFIG] Loading sovereign configuration..." -ForegroundColor Cyan

$ConfigPath = "C:\RawrXD\sovereign_config.json"

if (Test-Path $ConfigPath) {
    try {
        $Config = Get-Content -Path $ConfigPath -Raw -ErrorAction Stop | ConvertFrom-Json
        Write-Host "[CONFIG] Configuration loaded from $ConfigPath" -ForegroundColor Green
    } catch {
        Write-Warning "Config corrupted. Restoring defaults..."
        $Config = Get-DefaultConfig
        $Config | ConvertTo-Json | Out-File -FilePath $ConfigPath -Encoding utf8 -Force
    }
} else {
    $Config = Get-DefaultConfig
    $Config | ConvertTo-Json | Out-File -FilePath $ConfigPath -Encoding utf8 -Force
    Write-Host "[CONFIG] Default configuration created at $ConfigPath" -ForegroundColor Green
}

Write-Host "  BackupDirectory   : $($Config.BackupDirectory)"
Write-Host "  InboundStreamPath : $($Config.InboundStreamPath)"
Write-Host "  MaxLogRotation    : $($Config.MaxLogRotation)"
Write-Host "  AutoHealQuotes    : $($Config.AutoHealQuotes)"
Write-Host "  Encoding          : $($Config.Encoding)"

return $Config

function Get-DefaultConfig {
    return [PSCustomObject]@{
        BackupDirectory   = "C:\RawrXD\Backups"
        InboundStreamPath = "C:\RawrXD\InboundStream"
        MaxLogRotation    = 25
        Encoding          = "utf8"
        AutoHealQuotes    = $true
    }
}
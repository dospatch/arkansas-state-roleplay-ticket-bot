<#
update_service.ps1

Usage (run from repo root, can be non-admin):
- Pull latest code: .\scripts\update_service.ps1

This script:
- Runs git pull
- Updates virtualenv dependencies
- Restarts the Windows service (NSSM or sc.exe fallback)
#>

param(
    [string]$ServiceName = "TicketBot",
    [string]$WorkingDir = "$(Resolve-Path .)"
)

Set-StrictMode -Version Latest

Write-Host "Pulling latest from git..."
Push-Location $WorkingDir
try {
    git pull
} catch {
    Write-Warning "git pull failed: $_"
}

# Update dependencies
if (Test-Path "$WorkingDir\.venv\Scripts\python.exe") {
    Write-Host "Using venv; updating requirements..."
    & "$WorkingDir\.venv\Scripts\python.exe" -m pip install -r "$WorkingDir\requirements.txt"
} else {
    Write-Host "No venv found. Skipping dependency install."
}

# Restart service
$nssm = "$WorkingDir\tools\nssm\nssm.exe"
if (Test-Path $nssm) {
    Write-Host "Restarting service via NSSM: $ServiceName"
    & $nssm restart $ServiceName
} else {
    Write-Host "NSSM not found, attempting sc stop/start"
    sc.exe stop $ServiceName; Start-Sleep -s 2; sc.exe start $ServiceName
}

Pop-Location
Write-Host "Update complete."
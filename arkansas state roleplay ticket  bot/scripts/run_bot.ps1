<#
run_bot.ps1

A small wrapper that runs your bot in a loop, logs output, and restarts on crash with exponential backoff.
Usage:
  PowerShell -ExecutionPolicy Bypass -File .\scripts\run_bot.ps1 -PythonExe "C:\path\to\python.exe" -Script ticket_bot.py

Designed to be used by the Scheduled Task created by create_schtask.ps1.
#>
param(
    [string]$PythonExe = "",
    [string]$Script = "ticket_bot.py",
    [string]$WorkingDir = (Resolve-Path ..).Path,
    [int]$InitialDelay = 5
)

Set-StrictMode -Version Latest

if (-not $PythonExe) {
    $venvPython = Join-Path $WorkingDir '.venv\Scripts\python.exe'
    if (Test-Path $venvPython) { $PythonExe = $venvPython }
    else { $PythonExe = (Get-Command python -ErrorAction SilentlyContinue).Source }
}

if (-not (Test-Path $PythonExe)) { throw "Python executable not found. Provide -PythonExe or create a .venv" }

$logs = Join-Path $WorkingDir 'logs'
if (-not (Test-Path $logs)) { New-Item -ItemType Directory -Force -Path $logs | Out-Null }

$logFile = Join-Path $logs 'bot.log'
$restartDelay = $InitialDelay

while ($true) {
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$ts - Starting bot: $PythonExe $Script" | Out-File -FilePath $logFile -Append

    Push-Location $WorkingDir
    try {
        & $PythonExe -u $Script 2>&1 | ForEach-Object { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $_" } | Tee-Object -FilePath $logFile -Append
    } catch {
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - Error running bot: $_" | Out-File -FilePath $logFile -Append
    }
    Pop-Location

    "$([DateTime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) - Bot exited. Restarting in $restartDelay seconds..." | Out-File -FilePath $logFile -Append
    Start-Sleep -Seconds $restartDelay
    # Exponential backoff up to 5 minutes
    $restartDelay = [Math]::Min(300, [int]($restartDelay * 2))
}

<#
create_schtask.ps1

Creates a Scheduled Task that runs the wrapper script at system startup as the SYSTEM account.
Requires Administrator privileges.

Usage (run as Admin):
  PowerShell -ExecutionPolicy Bypass -File .\scripts\create_schtask.ps1 -TaskName TicketBot

Parameters:
 -TaskName: name of the scheduled task
 -PythonExe: absolute path to python exe (defaults to ./.venv/Scripts/python.exe if present)
 -Script: the bot entry script (default: ticket_bot.py)
 -WorkingDir: repository root (default: current folder)

After registering, run `Start-ScheduledTask -TaskName TicketBot` to start immediately.
#>
param(
    [string]$TaskName = 'TicketBot',
    [string]$PythonExe = '',
    [string]$Script = 'ticket_bot.py',
    [string]$WorkingDir = (Resolve-Path .).Path
)

Set-StrictMode -Version Latest

if (-not $PythonExe) {
    $venv = Join-Path $WorkingDir '.venv\Scripts\python.exe'
    if (Test-Path $venv) { $PythonExe = $venv }
    else { $PythonExe = (Get-Command python -ErrorAction SilentlyContinue).Source }
}

if (-not (Test-Path $PythonExe)) { throw "Python executable not found. Provide -PythonExe or create a .venv" }

$wrapper = Join-Path $WorkingDir 'scripts\run_bot.ps1'
if (-not (Test-Path $wrapper)) { throw "Wrapper script not found at $wrapper" }

$arg = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$wrapper`" -PythonExe `"$PythonExe`" -Script `"$Script`" -WorkingDir `"$WorkingDir`""
$action = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument $arg
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -RunLevel Highest -LogonType ServiceAccount

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Force

Write-Host "Task '$TaskName' registered. Start with: Start-ScheduledTask -TaskName $TaskName"
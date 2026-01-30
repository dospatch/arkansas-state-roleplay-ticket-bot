<#
install_nssm_and_create_service.ps1

Usage (run as Administrator):
- Open PowerShell as Administrator
- cd to repository root
- .\scripts\install_nssm_and_create_service.ps1 -ServiceName "TicketBot" -PythonExe "C:\path\to\python.exe"

This script:
- Downloads NSSM (if not present) and extracts it to .\tools\nssm
- Registers a Windows service that runs your bot with NSSM
- Configures stdout/stderr logs and sets working directory to repo root
#>
param(
    [string]$ServiceName = "TicketBot",
    [string]$PythonExe = "",
    [string]$Script = "ticket_bot.py",
    [string]$WorkingDir = "$(Resolve-Path .)"
)

Set-StrictMode -Version Latest

function Download-And-Extract-Nssm {
    $zipUrl = 'https://nssm.cc/release/nssm-2.24.zip'
    $toolsDir = Join-Path $PSScriptRoot '..\tools' | Resolve-Path -Relative
    $nssmDir = Join-Path (Join-Path $PSScriptRoot '..\tools') 'nssm'
    if (Test-Path $nssmDir) { return $nssmDir }

    Write-Host "Downloading NSSM..."
    $tmp = Join-Path $env:TEMP "nssm.zip"
    Invoke-WebRequest -Uri $zipUrl -OutFile $tmp -UseBasicParsing
    Write-Host "Extracting NSSM to $toolsDir"
    Expand-Archive -LiteralPath $tmp -DestinationPath (Join-Path $PSScriptRoot '..\tools') -Force
    Remove-Item $tmp -Force

    # The zip contains a subfolder like nssm-2.24\win64
    $dirs = Get-ChildItem -Path (Join-Path $PSScriptRoot '..\tools') -Directory | Where-Object { $_.Name -like 'nssm*' }
    if ($dirs.Count -gt 0) {
        $source = Join-Path $dirs[0].FullName 'win64'
        $dest = Join-Path (Join-Path $PSScriptRoot '..\tools') 'nssm'
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        Copy-Item -Path (Join-Path $source '*') -Destination $dest -Recurse -Force
        return $dest
    }
    throw "Failed to prepare NSSM"
}

Write-Host "Preparing NSSM and service files..."
$nssmDir = Download-And-Extract-Nssm
$nssmExe = Join-Path $nssmDir 'nssm.exe'
if (-not (Test-Path $nssmExe)) { throw "nssm.exe not found at $nssmExe" }

# Find Python exe: prefer given path, then venv, then global
if (-not $PythonExe) {
    $venvPython = Join-Path $WorkingDir '.venv\Scripts\python.exe'
    if (Test-Path $venvPython) { $PythonExe = $venvPython }
    else {
        $PythonExe = (Get-Command python.exe -ErrorAction SilentlyContinue).Source
    }
}

if (-not (Test-Path $PythonExe)) { throw "Python executable not found. Provide -PythonExe or create a .venv" }

$serviceExe = "$PythonExe"
$serviceArgs = "`"$WorkingDir\$Script`""

Write-Host "Installing service '$ServiceName' using NSSM"
& "$nssmExe" install $ServiceName $serviceExe $serviceArgs
& "$nssmExe" set $ServiceName AppDirectory $WorkingDir
& "$nssmExe" set $ServiceName AppStdout (Join-Path $WorkingDir "logs\$ServiceName.stdout.log")
& "$nssmExe" set $ServiceName AppStderr (Join-Path $WorkingDir "logs\$ServiceName.stderr.log")
& "$nssmExe" set $ServiceName Start SERVICE_AUTO_START

# Ensure logs dir
New-Item -ItemType Directory -Force -Path (Join-Path $WorkingDir 'logs') | Out-Null

Write-Host "Service $ServiceName installed. Starting service..."
& "$nssmExe" start $ServiceName

Write-Host "Done. Use 'nssm stop $ServiceName' or 'nssm restart $ServiceName' to control the service."
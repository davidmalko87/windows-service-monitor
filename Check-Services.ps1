<#
.SYNOPSIS
    Checks the automatic services of this computer once and logs the result.

.DESCRIPTION
    Runner for Windows Task Scheduler around Test-StoppedServices from the module next to it.
    Every run adds one line to the log file.

    Exit codes: 0 = the check ran (and an alert was sent if services are stopped),
                1 = the services could not be checked or the alert could not be sent.

.EXAMPLE
    .\Check-Services.ps1

.NOTES
    Author:   David Malko
    Date:     2026-12-25
    Version:  1.3.0
#>
#Requires -Version 5.1

Set-StrictMode -Version Latest

# ---------------------------------------------------------------------------
# Configuration - update these values before running the script
# ---------------------------------------------------------------------------
$SMTPServer       = 'smtp.example.com'
$FromEmailAddress = 'alerts@example.com'
$ToEmailAddress   = 'admin@example.com'
$LogFile          = Join-Path $PSScriptRoot 'Check-Services.log'

# Automatic services that end by themselves when they have nothing to do. A healthy computer
# would send an alert about them on every run. Wildcards are allowed; adjust the list to yours.
$ExcludeService   = @(
    'clr_optimization_v*'   # .NET native image generation
    'edgeupdate'            # Microsoft Edge updates
    'GoogleUpdater*'        # Google updates
    'gupdate'               # Google updates, older versions
    'MapsBroker'            # offline maps
    'RemoteRegistry'        # starts on demand
    'sppsvc'                # licence checks
    'TrustedInstaller'      # Windows servicing
)

# ---------------------------------------------------------------------------

function Write-RunLog {
    param([string]$Message)
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Message"
    try {
        Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8 -ErrorAction Stop
    }
    catch {
        Write-Warning "Cannot write to ${LogFile}: $($_.Exception.Message)"
    }
}

try {
    Import-Module (Join-Path $PSScriptRoot 'WindowsServiceMonitor.psd1') -Force -ErrorAction Stop
    $stopped = @(Test-StoppedServices -SMTPServer $SMTPServer -FromEmailAddress $FromEmailAddress `
        -ToEmailAddress $ToEmailAddress -ExcludeService $ExcludeService -ErrorAction Stop)

    if ($stopped.Count -gt 0) {
        $names = ($stopped | ForEach-Object { $_.Name }) -join ', '
        Write-RunLog "ALERT sent to ${ToEmailAddress}: $names"
        $stopped
    }
    else {
        Write-RunLog 'OK all automatic services are running'
    }
    exit 0
}
catch {
    Write-RunLog "ERROR $($_.Exception.Message)"
    Write-Warning $_.Exception.Message
    exit 1
}

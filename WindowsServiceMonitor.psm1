Set-StrictMode -Version Latest

<#
.SYNOPSIS
    Monitors Windows services and sends an email alert when automatic services are stopped.

.DESCRIPTION
    Queries all Windows services configured for Automatic startup. If any are found
    in a Stopped state, an email notification is sent to the specified recipient and
    the stopped services are returned.
    Intended to be run periodically via Windows Task Scheduler (see Check-Services.ps1).

    If the services cannot be read or the email cannot be sent, the function writes an
    error. Call it with -ErrorAction Stop to catch that in a script.

.PARAMETER SMTPServer
    Hostname or IP address of the SMTP server used to send alert emails.

.PARAMETER FromEmailAddress
    The sender email address for alert notifications.

.PARAMETER ToEmailAddress
    The recipient email address for alert notifications.

.PARAMETER ExcludeService
    Names of services that may be stopped, wildcards allowed. Some automatic services end
    by themselves when they have nothing to do, for example 'edgeupdate' or 'sppsvc'.

.OUTPUTS
    The stopped services the alert is about, or nothing when all of them are running.

.EXAMPLE
    Test-StoppedServices -SMTPServer "smtp.example.com" -FromEmailAddress "alerts@example.com" -ToEmailAddress "admin@example.com"

.EXAMPLE
    Test-StoppedServices -SMTPServer "smtp.example.com" -FromEmailAddress "alerts@example.com" -ToEmailAddress "admin@example.com" -ExcludeService 'edgeupdate', 'GoogleUpdater*'

.NOTES
    Author:   David Malko
    Date:     2026-12-25
    Version:  1.3.0
    Requires: Windows PowerShell 5.1 or later, Windows
#>
Function Test-StoppedServices {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '',
        Justification = 'Public name since 1.0.0; renaming it would break existing scripts.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$SMTPServer,

        [Parameter(Mandatory)]
        [string]$FromEmailAddress,

        [Parameter(Mandatory)]
        [string]$ToEmailAddress,

        [string[]]$ExcludeService = @()
    )

    $computerName = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { [System.Net.Dns]::GetHostName() }

    $stoppedServices = @()

    try {
        # A few protected services can refuse to be read; that must not hide all the others.
        $services = @(Get-Service -ErrorAction SilentlyContinue)
        if ($services.Count -eq 0) {
            throw 'Windows returned no services at all.'
        }

        $stoppedServices = @($services | Where-Object {
            $service = $_
            ($service.Status -eq 'Stopped') -and ($service.StartType -eq 'Automatic') -and
            -not ($ExcludeService | Where-Object { $service.Name -like $_ })
        })

        if ($stoppedServices.Count -gt 0) {
            # Without a width Out-String cuts long display names at the size of the console.
            $stoppedServicesTable = $stoppedServices |
                Format-Table -AutoSize -Property Status, Name, DisplayName | Out-String -Width 250
            $body = @"
The following services are not running:

$stoppedServicesTable

Please check $computerName server immediately!
"@
            Send-MailMessage `
                -From $FromEmailAddress `
                -To $ToEmailAddress `
                -Subject "Alert: Stopped Automatic Services on $computerName" `
                -Body $body `
                -Encoding ([System.Text.Encoding]::UTF8) `
                -SmtpServer $SMTPServer `
                -ErrorAction Stop

            $stoppedServices
        }
    }
    catch {
        $reason = $_.Exception.Message
        if ($stoppedServices.Count -gt 0) {
            $names = ($stoppedServices | ForEach-Object { $_.Name }) -join ', '
            Write-Error "The alert about stopped services ($names) could not be sent: $reason"
        }
        else {
            Write-Error "The services could not be checked: $reason"
        }
    }
}

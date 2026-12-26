# windows-service-monitor

> PowerShell script that monitors Windows services and sends an email alert when any automatic-startup service is found stopped.

[![CI](https://github.com/davidmalko87/windows-service-monitor/actions/workflows/ci.yml/badge.svg)](https://github.com/davidmalko87/windows-service-monitor/actions/workflows/ci.yml)
[![Version](https://img.shields.io/badge/version-1.3.0-blue)](CHANGELOG.md)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue?logo=powershell)](https://microsoft.com/powershell)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-Windows-0078D6?logo=windows)](https://www.microsoft.com/windows)
[![Last Commit](https://img.shields.io/github/last-commit/davidmalko87/windows-service-monitor)](https://github.com/davidmalko87/windows-service-monitor/commits/main)
[![Open Issues](https://img.shields.io/github/issues/davidmalko87/windows-service-monitor)](https://github.com/davidmalko87/windows-service-monitor/issues)

## Why?

Windows does not natively send alerts when a service crashes or fails to start. Polling Task Manager or Event Viewer after the fact wastes time. This script slots into **Windows Task Scheduler** to run on a regular cadence, and emails you the moment any automatic-startup service is in a stopped state — before users start filing tickets.

## Features

| Feature | Description |
|---|---|
| Automatic service detection | Queries every service with `StartType = Automatic` and flags those in the `Stopped` state |
| Email alerts | Sends a formatted email listing all affected services via any SMTP server |
| Hostname identification | Includes the server name in the email subject for instant triage in multi-server environments |
| Exclusion list | Services that end by themselves (updaters, licence checks) can be left out, wildcards included |
| Run log and exit code | One line per run in `Check-Services.log`; exit code 1 when the check or the alert failed |
| Zero dependencies | A small module and a runner script — nothing to install |
| Task Scheduler ready | Designed to run headlessly on any schedule via `powershell.exe -File` |

## Quick Start

### 1. Download

```powershell
git clone https://github.com/davidmalko87/windows-service-monitor.git
cd windows-service-monitor
```

### 2. Configure

Open `Check-Services.ps1` and update the variables at the top of the file:

```powershell
$SMTPServer       = 'smtp.example.com'    # SMTP server hostname or IP
$FromEmailAddress = 'alerts@example.com'  # Sender address
$ToEmailAddress   = 'admin@example.com'   # Recipient address
```

### 3. Run

```powershell
.\Check-Services.ps1
```

No output means all automatic services are running. An email is sent only when stopped services are found.

Before you schedule the script, run it once and look at `Check-Services.log`. If it reports services that are normally stopped on this computer, add them to `$ExcludeService`.

## Configuration Reference

All configuration is done directly in `Check-Services.ps1`:

| Variable | Required | Description | Example |
|---|---|---|---|
| `$SMTPServer` | Yes | Hostname or IP of the SMTP relay | `'smtp.office365.com'` |
| `$FromEmailAddress` | Yes | Sender email address | `'alerts@corp.com'` |
| `$ToEmailAddress` | Yes | Recipient email address | `'ops-team@corp.com'` |
| `$ExcludeService` | No | Services that may be stopped, wildcards allowed; comes with a list of common ones | `'edgeupdate', 'GoogleUpdater*'` |
| `$LogFile` | No | One line is added per run | `'C:\Logs\services.log'` |

Or import the module and call the function directly:

```powershell
Import-Module .\WindowsServiceMonitor.psd1
Test-StoppedServices `
    -SMTPServer       'smtp.example.com' `
    -FromEmailAddress 'alerts@example.com' `
    -ToEmailAddress   'admin@example.com' `
    -ExcludeService   'edgeupdate', 'sppsvc'
```

The function returns the stopped services. If the services cannot be read or the email cannot be sent, it writes an error; use `-ErrorAction Stop` to catch it in your own script.

### Exit codes of `Check-Services.ps1`

| Code | Meaning |
|---|---|
| `0` | The check ran; if services are stopped, the alert was sent |
| `1` | The services could not be checked or the alert could not be sent; the reason is in the log |

## Scheduling with Task Scheduler

1. Open **Task Scheduler** → Create Task
2. **Triggers** tab → New → set your interval (e.g. every 15 minutes)
3. **Actions** tab → New:
   - **Program:** `powershell.exe`
   - **Arguments:** `-NonInteractive -ExecutionPolicy Bypass -File "C:\path\to\Check-Services.ps1"`
4. **General** tab → run under an account with permissions to query services, send mail and write `Check-Services.log`

## Example Alert Email

**Subject:** `Alert: Stopped Automatic Services on SERVER01`

```
The following services are not running:

Status   Name     DisplayName
------   ----     -----------
Stopped  wuauserv Windows Update
Stopped  BITS     Background Intelligent Transfer Service

Please check SERVER01 server immediately!
```

## Project Structure

```
windows-service-monitor/
├── .github/
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug_report.yml
│   │   └── feature_request.yml
│   ├── workflows/
│   │   ├── ci.yml        ← lint + Pester tests on every push/PR
│   │   ├── publish.yml   ← publish to PSGallery on v* tag
│   │   ├── release.yml   ← create GitHub Release on v* tag
│   │   └── stale.yml     ← close stale issues/PRs
│   ├── dependabot.yml
│   └── PULL_REQUEST_TEMPLATE.md
├── .gitignore
├── tests/
│   └── WindowsServiceMonitor.Tests.ps1
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE
├── README.md
├── WindowsServiceMonitor.psd1   ← canonical version source
├── WindowsServiceMonitor.psm1   ← module (exported functions)
└── Check-Services.ps1           ← thin runner script
```

## Known Limitations

- **Windows only** — relies on `Get-Service` and `Send-MailMessage`, which require Windows. In CI the linter also runs on Linux; the tests run on Windows.
- **No SMTP authentication** — `Send-MailMessage` is used without credentials. For authenticated SMTP (Office 365, Gmail SMTP relay) you will need to add `-Credential` and `-UseSsl` parameters.
- **`Send-MailMessage` is deprecated** in PowerShell 7+ (though still functional). A future version may migrate to `Send-MgUserMail` or similar.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for the semver policy, two-file update rule, and development workflow.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for the full release history.

## License

[MIT](LICENSE) © 2024 David Malko

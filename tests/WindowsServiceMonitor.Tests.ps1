#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }

# Mocks define their data inline: whether a mock can see variables of the test depends on the
# Pester version, and the module runs in strict mode.

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../WindowsServiceMonitor.psd1') -Force
    $mail = @{ SMTPServer = 'smtp.test'; FromEmailAddress = 'from@test.com'; ToEmailAddress = 'to@test.com' }
}

Describe 'Test-StoppedServices' {

    Context 'when all automatic services are running' {

        BeforeEach {
            Mock -CommandName Get-Service -ModuleName WindowsServiceMonitor -MockWith {
                [PSCustomObject]@{ Name = 'Spooler'; DisplayName = 'Print Spooler'; Status = 'Running'; StartType = 'Automatic' }
                [PSCustomObject]@{ Name = 'Fax'; DisplayName = 'Fax'; Status = 'Stopped'; StartType = 'Manual' }
            }
            Mock -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -MockWith {}
        }

        It 'does not send an email and returns nothing' {
            Test-StoppedServices @mail | Should -BeNullOrEmpty
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 0 -Exactly
        }
    }

    Context 'when stopped automatic services are found' {

        BeforeEach {
            Mock -CommandName Get-Service -ModuleName WindowsServiceMonitor -MockWith {
                [PSCustomObject]@{ Name = 'wuauserv'; DisplayName = 'Windows Update'; Status = 'Stopped'; StartType = 'Automatic' }
            }
            Mock -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -MockWith {}
        }

        It 'sends exactly one email' {
            Test-StoppedServices @mail
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 1 -Exactly
        }

        It 'uses the provided SMTP server' {
            Test-StoppedServices @mail
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 1 `
                -ParameterFilter { $SmtpServer -eq 'smtp.test' }
        }

        It 'sends from the correct address' {
            Test-StoppedServices @mail
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 1 `
                -ParameterFilter { $From -eq 'from@test.com' }
        }

        It 'sends to the correct address' {
            Test-StoppedServices @mail
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 1 `
                -ParameterFilter { $To -eq 'to@test.com' }
        }

        It 'includes the service name in the email body' {
            Test-StoppedServices @mail
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 1 `
                -ParameterFilter { $Body -match 'wuauserv' }
        }

        It 'returns the stopped service' {
            $found = @(Test-StoppedServices @mail)
            $found.Count   | Should -Be 1
            $found[0].Name | Should -Be 'wuauserv'
        }
    }

    Context 'when services are excluded' {

        BeforeEach {
            Mock -CommandName Get-Service -ModuleName WindowsServiceMonitor -MockWith {
                foreach ($name in 'edgeupdate', 'GoogleUpdaterService160.0', 'LanmanServer') {
                    [PSCustomObject]@{ Name = $name; DisplayName = $name; Status = 'Stopped'; StartType = 'Automatic' }
                }
            }
            Mock -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -MockWith {}
        }

        It 'reports only the others' {
            $found = @(Test-StoppedServices @mail -ExcludeService 'edgeupdate', 'GoogleUpdater*')
            ($found | ForEach-Object { $_.Name }) -join ',' | Should -Be 'LanmanServer'
        }

        It 'reports all of them without a list' {
            @(Test-StoppedServices @mail).Count | Should -Be 3
        }

        It 'sends nothing when every stopped service is excluded' {
            Test-StoppedServices @mail -ExcludeService '*'
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 0 -Exactly
        }
    }

    Context 'when display names are long or not English' {

        BeforeEach {
            Mock -CommandName Get-Service -ModuleName WindowsServiceMonitor -MockWith {
                # 0x0421 is a Cyrillic letter; written as a code point, this file stays plain ASCII.
                $displayName = [string][char]0x0421 + (' long' * 30) + ' END'
                [PSCustomObject]@{ Name = 'svc'; DisplayName = $displayName; Status = 'Stopped'; StartType = 'Automatic' }
            }
            Mock -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -MockWith {}
        }

        It 'sends the whole name' {
            Test-StoppedServices @mail
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 1 `
                -ParameterFilter { $Body.Contains([string][char]0x0421) -and $Body.Contains('long END') }
        }

        It 'sends it as UTF-8' {
            Test-StoppedServices @mail
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 1 `
                -ParameterFilter { "$Encoding" -match 'UTF-?8' }
        }
    }

    Context 'when Get-Service throws an error' {

        BeforeEach {
            Mock -CommandName Get-Service -ModuleName WindowsServiceMonitor -MockWith { throw 'Access denied' }
            Mock -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -MockWith {}
        }

        It 'does not throw' {
            { Test-StoppedServices @mail -ErrorAction SilentlyContinue } | Should -Not -Throw
        }

        It 'reports the reason' {
            Test-StoppedServices @mail -ErrorAction SilentlyContinue -ErrorVariable problems
            "$problems" | Should -Match 'could not be checked: Access denied'
        }

        It 'does not send an email' {
            Test-StoppedServices @mail -ErrorAction SilentlyContinue
            Should -Invoke -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -Times 0 -Exactly
        }
    }

    Context 'when Windows returns no services' {

        BeforeEach {
            Mock -CommandName Get-Service -ModuleName WindowsServiceMonitor -MockWith {}
            Mock -CommandName Send-MailMessage -ModuleName WindowsServiceMonitor -MockWith {}
        }

        It 'does not take that for a healthy computer' {
            Test-StoppedServices @mail -ErrorAction SilentlyContinue -ErrorVariable problems
            "$problems" | Should -Match 'no services at all'
        }
    }
}

Describe 'Check-Services.ps1' {

    BeforeAll {
        # Runs the real script and module in a new process, as Task Scheduler does. Only the two
        # Windows commands are replaced; functions win over cmdlets of the same name.
        function Invoke-Runner {
            param([string]$Services, [string]$MailServer = '', [string]$LogName = 'Check-Services.log',
                [string]$Command = '& (Join-Path $PSScriptRoot "Check-Services.ps1")')
            $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString())
            $null = New-Item -ItemType Directory -Path $folder
            foreach ($file in 'Check-Services.ps1', 'WindowsServiceMonitor.psm1', 'WindowsServiceMonitor.psd1') {
                Copy-Item -Path (Join-Path $PSScriptRoot "../$file") -Destination $folder
            }
            $runner = Join-Path $folder 'Check-Services.ps1'
            Set-Content -Path $runner -Value (Get-Content -Path $runner -Raw).Replace("'Check-Services.log'", "'$LogName'")
            $start = Join-Path $folder 'start.ps1'
            Set-Content -Path $start -Value @(
                'function global:New-Fake($Name, $Status) { [PSCustomObject]@{ Name = $Name; DisplayName = $Name; Status = $Status; StartType = "Automatic" } }'
                "function global:Get-Service { [CmdletBinding()] param() $Services }"
                'function global:Send-MailMessage {'
                '    [CmdletBinding()] param($From, $To, $Subject, $Body, $SmtpServer, $Encoding)'
                "    $MailServer"
                '}'
                $Command
                'exit $LASTEXITCODE'
            )
            $engine = (Get-Process -Id $PID).Path
            $output = & $engine -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $start
            $log = Join-Path $folder $LogName
            [PSCustomObject]@{
                ExitCode = $LASTEXITCODE
                Output   = "$output"
                Log      = $(if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Raw } else { '' })
            }
        }
    }

    It 'logs a healthy run and stays silent' {
        $run = Invoke-Runner -Services 'New-Fake Spooler Running'
        $run.ExitCode | Should -Be 0
        $run.Output   | Should -BeNullOrEmpty
        $run.Log      | Should -Match 'OK all automatic services are running'
    }

    It 'logs which services an alert was sent for' {
        $run = Invoke-Runner -Services 'New-Fake Spooler Stopped; New-Fake W32Time Stopped; New-Fake Dnscache Running'
        $run.ExitCode | Should -Be 0
        $run.Log      | Should -Match 'ALERT sent to admin@example.com: Spooler, W32Time'
    }

    It 'checks the other services when one of them cannot be read' {
        # Like the real cmdlet: without -ErrorAction, the preference of the caller decides what the error does.
        $run = Invoke-Runner -Services ('$action = $PSCmdlet.SessionState.PSVariable.GetValue("ErrorActionPreference"); ' +
            'if ($PSBoundParameters.ContainsKey("ErrorAction")) { $action = $PSBoundParameters["ErrorAction"] }; ' +
            'New-Fake Spooler Stopped; Write-Error "Service X cannot be queried" -ErrorAction $action; New-Fake W32Time Stopped')
        $run.ExitCode | Should -Be 0
        $run.Log      | Should -Match 'ALERT sent to admin@example.com: Spooler, W32Time'
    }

    It 'writes to a log file whose name contains brackets' {
        (Invoke-Runner -Services 'New-Fake Spooler Running' -LogName 'services [1].log').Log | Should -Match 'OK all automatic services'
    }

    It 'does not alert about updaters that end by themselves' {
        $run = Invoke-Runner -Services 'New-Fake edgeupdate Stopped; New-Fake GoogleUpdaterService160.0 Stopped; New-Fake sppsvc Stopped'
        $run.Log | Should -Match 'OK all automatic services are running'
    }

    It 'logs the reason and exits with 1 when the mail server refuses the alert' {
        $run = Invoke-Runner -Services 'New-Fake Spooler Stopped' -MailServer 'Write-Error "relay refused"'
        $run.ExitCode | Should -Be 1
        $run.Log      | Should -Match 'ERROR The alert about stopped services \(Spooler\) could not be sent: relay refused'
    }

    It 'is not needed to notice a refused alert: the function reports it as well' {
        $call = 'Import-Module (Join-Path $PSScriptRoot "WindowsServiceMonitor.psd1"); ' +
            '$found = @(Test-StoppedServices -SMTPServer s -FromEmailAddress a@b.test -ToEmailAddress a@b.test ' +
            '-ErrorAction SilentlyContinue -ErrorVariable problems); "returned $($found.Count); $problems"'
        $run = Invoke-Runner -Services 'New-Fake Spooler Stopped' -MailServer 'Write-Error "relay refused"' -Command $call
        $run.Output | Should -Match 'returned 0; .*\(Spooler\) could not be sent: relay refused'
    }

    It 'logs the reason and exits with 1 when the services cannot be read' {
        $run = Invoke-Runner -Services 'throw "Access denied"'
        $run.ExitCode | Should -Be 1
        $run.Log      | Should -Match 'ERROR The services could not be checked: Access denied'
    }
}

Describe 'Version' {

    It 'is the same in the manifest, the module, the runner and the changelog' {
        $root    = Join-Path $PSScriptRoot '..'
        $version = [regex]::Escape((Import-PowerShellDataFile -Path (Join-Path $root 'WindowsServiceMonitor.psd1')).ModuleVersion)
        foreach ($file in 'WindowsServiceMonitor.psm1', 'Check-Services.ps1') {
            Get-Content -Path (Join-Path $root $file) -Raw | Should -Match "Version:\s+$version"
        }
        Get-Content -Path (Join-Path $root 'CHANGELOG.md') -Raw | Should -Match "## \[$version\]"
    }
}

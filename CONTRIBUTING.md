# Contributing

Thank you for considering a contribution to **windows-service-monitor**!

## Semantic Versioning Policy

This project follows [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`):

| Change type | Version component |
|---|---|
| Bug fix, typo, documentation-only correction | PATCH (`x.y.Z`) |
| New feature, new parameter, new behaviour (backwards-compatible) | MINOR (`x.Y.0`) |
| Breaking change (renamed function, removed parameter, changed defaults) | MAJOR (`X.0.0`) |

## Two-File Update Rule

**Every change that ships in a release must update exactly these two files together in the same commit:**

1. **`WindowsServiceMonitor.psd1`** — bump `ModuleVersion` to the new semver value.
2. **`CHANGELOG.md`** — add a new `## [x.y.z] - YYYY-MM-DD` section documenting what changed.

The headers of `WindowsServiceMonitor.psm1` and `Check-Services.ps1` show the version too; a test checks that all of them agree.

Pull requests that change behaviour without updating both files will not be merged.

## Development Workflow

1. Fork the repository and create a feature branch from `main`.
2. Make your changes: the logic is in `WindowsServiceMonitor.psm1`, `Check-Services.ps1` only runs it (manifest / changelog as above).
3. Run **PSScriptAnalyzer** and the **Pester** tests before opening a PR (they need Pester 5 or later; Windows comes with 3.4):
   ```powershell
   Install-Module PSScriptAnalyzer -Force -Scope CurrentUser
   Invoke-ScriptAnalyzer -Path . -Severity Error,Warning

   Install-Module Pester -Force -Scope CurrentUser -MinimumVersion 5.0 -SkipPublisherCheck
   Invoke-Pester -Path ./tests
   ```
4. Open a pull request using the provided PR template and fill in every section.

## Code Style

- Follow [PowerShell Best Practices](https://poshcode.gitbook.io/powershell-practice-and-style/).
- Use approved PowerShell verbs (`Get-`, `Set-`, `Test-`, `Invoke-`, etc.).
- Use `$env:COMPUTERNAME` instead of the `hostname` command.
- Prefer single-quoted strings unless variable expansion is required.
- Keep the tool self-contained — no external module dependencies.
- Keep `.ps1`, `.psm1` and `.psd1` files plain ASCII; Windows PowerShell 5.1 misreads UTF-8 without a BOM.

## Reporting Issues

Use the GitHub issue templates for [bug reports](.github/ISSUE_TEMPLATE/bug_report.yml)
and [feature requests](.github/ISSUE_TEMPLATE/feature_request.yml).

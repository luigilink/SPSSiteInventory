# The settings loader validates the optional WebReport section before the scan starts. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function New-SettingsFile {
        param ([string]$Name, [string]$WebReport)
        $path = Join-Path $TestDrive $Name
        @"
@{
    EnvName = 'TEST'
    Scoring = @{
        Weights = @{ EventReceivers = 0.2; Workflow2010Count = 3.0 }
        Thresholds = @{ Moderate = 1.0; Complex = 6.0 }
        BlockingSignals = @()
    }
    $WebReport
}
"@ | Set-Content -Path $path -Encoding UTF8
        $path
    }
}

Describe 'Get-SPSInventorySetting and WebReport' {
    It 'loads a file with the section, and gives it as it is written' {
        $path = New-SettingsFile -Name 'web-valid.psd1' -WebReport 'WebReport = @{ Enabled = $true }'

        (Get-SPSInventorySetting -Path $path).WebReport.Enabled | Should -BeTrue
    }

    It 'loads a file without the section, with an empty one and with the report turned off' {
        foreach ($section in '', 'WebReport = @{}', 'WebReport = @{ Enabled = $false }') {
            $path = New-SettingsFile -Name 'web-none.psd1' -WebReport $section

            { Get-SPSInventorySetting -Path $path } | Should -Not -Throw
        }
    }

    It 'rejects a value that is not a boolean, naming the file' {
        $path = New-SettingsFile -Name 'web-string.psd1' -WebReport "WebReport = @{ Enabled = 'false' }"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage '*web-string.psd1*WebReport.Enabled must be $true or $false.*'
    }

    It 'rejects a setting that is not Enabled, naming the file' {
        $path = New-SettingsFile -Name 'web-key.psd1' -WebReport 'WebReport = @{ Enable = $true }'

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage '*web-key.psd1*WebReport.Enable is not a setting of the WebReport section*'
    }

    It 'rejects a WebReport that is not a hashtable, naming the file' {
        $path = New-SettingsFile -Name 'web-type.psd1' -WebReport 'WebReport = $true'

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage "*web-type.psd1*the 'WebReport' section must be a hashtable*"
    }
}

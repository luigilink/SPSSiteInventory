# The settings loader validates the optional Collectors section before the scan starts. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function New-SettingsFile {
        param ([string]$Name, [string]$Collectors)
        $path = Join-Path $TestDrive $Name
        @"
@{
    EnvName = 'TEST'
    Scoring = @{
        Weights = @{ FileVersionCount = 0.02; Workflow2010Count = 3.0 }
        Thresholds = @{ Moderate = 1.0; Complex = 6.0 }
        BlockingSignals = @()
    }
    $Collectors
}
"@ | Set-Content -Path $path -Encoding UTF8
        $path
    }
}

Describe 'Get-SPSInventorySetting and Collectors' {
    It 'loads a file with the section, and gives it as it is written' {
        $path = New-SettingsFile -Name 'collectors-valid.psd1' -Collectors "Collectors = @{ Exclude = @('FileVersionCount', 'CheckedOutFileCount') }"

        $settings = Get-SPSInventorySetting -Path $path

        $settings.Collectors.Exclude | Should -Be @('FileVersionCount', 'CheckedOutFileCount')
    }

    It 'loads a file without the section, with an empty one and with an empty list' {
        foreach ($collectors in '', 'Collectors = @{}', 'Collectors = @{ Exclude = @() }') {
            $path = New-SettingsFile -Name 'collectors-none.psd1' -Collectors $collectors

            { Get-SPSInventorySetting -Path $path } | Should -Not -Throw
        }
    }

    It 'rejects a mandatory signal, naming the file' {
        $path = New-SettingsFile -Name 'collectors-mandatory.psd1' -Collectors "Collectors = @{ Exclude = @('Workflow2010Count') }"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage '*collectors-mandatory.psd1*Collectors.Exclude cannot skip Workflow2010Count*'
    }

    It 'rejects an unknown name, naming the file and the name' {
        $path = New-SettingsFile -Name 'collectors-unknown.psd1' -Collectors "Collectors = @{ Exclude = @('FileVersion') }"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage "*collectors-unknown.psd1*Collectors.Exclude names 'FileVersion'*"
    }

    It 'rejects a Collectors that is not a hashtable, naming the file' {
        $path = New-SettingsFile -Name 'collectors-type.psd1' -Collectors "Collectors = @('FileVersionCount')"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage "*collectors-type.psd1*the 'Collectors' section must be a hashtable*"
    }
}

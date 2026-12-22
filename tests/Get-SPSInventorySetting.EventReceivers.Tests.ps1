# The settings loader validates the optional EventReceivers section before the scan starts. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function New-SettingsFile {
        param ([string]$Name, [string]$EventReceivers)
        $path = Join-Path $TestDrive $Name
        @"
@{
    EnvName = 'TEST'
    Scoring = @{
        Weights = @{ EventReceivers = 0.2; Workflow2010Count = 3.0 }
        Thresholds = @{ Moderate = 1.0; Complex = 6.0 }
        BlockingSignals = @()
    }
    $EventReceivers
}
"@ | Set-Content -Path $path -Encoding UTF8
        $path
    }
}

Describe 'Get-SPSInventorySetting and EventReceivers' {
    It 'loads a file with the section, and gives it as it is written' {
        $path = New-SettingsFile -Name 'receivers-valid.psd1' -EventReceivers "EventReceivers = @{ IgnoreAssemblies = @('TrendMicro.PortalProtect.*', 'Contoso.Agent') }"

        $settings = Get-SPSInventorySetting -Path $path

        $settings.EventReceivers.IgnoreAssemblies | Should -Be @('TrendMicro.PortalProtect.*', 'Contoso.Agent')
    }

    It 'loads a file without the section, with an empty one and with an empty list' {
        foreach ($section in '', 'EventReceivers = @{}', 'EventReceivers = @{ IgnoreAssemblies = @() }') {
            $path = New-SettingsFile -Name 'receivers-none.psd1' -EventReceivers $section

            { Get-SPSInventorySetting -Path $path } | Should -Not -Throw
        }
    }

    It 'rejects a pattern made only of wildcards, naming the file' {
        $path = New-SettingsFile -Name 'receivers-all.psd1' -EventReceivers "EventReceivers = @{ IgnoreAssemblies = @('*') }"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage "*receivers-all.psd1*EventReceivers.IgnoreAssemblies cannot have '*'*"
    }

    It 'rejects a pattern that is not valid, naming the file' {
        $path = New-SettingsFile -Name 'receivers-bad.psd1' -EventReceivers "EventReceivers = @{ IgnoreAssemblies = @('Contoso.[') }"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage '*receivers-bad.psd1*EventReceivers.IgnoreAssemblies has ''Contoso.`[''*'
    }

    It 'rejects a setting that is not IgnoreAssemblies, naming the file' {
        $path = New-SettingsFile -Name 'receivers-key.psd1' -EventReceivers "EventReceivers = @{ Ignore = @('Contoso.Agent') }"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage '*receivers-key.psd1*EventReceivers.Ignore is not a setting of the EventReceivers section*'
    }

    It 'rejects an EventReceivers that is not a hashtable, naming the file' {
        $path = New-SettingsFile -Name 'receivers-type.psd1' -EventReceivers "EventReceivers = @('Contoso.Agent')"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage "*receivers-type.psd1*the 'EventReceivers' section must be a hashtable*"
    }
}

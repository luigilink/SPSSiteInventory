# The detail of a site collection says that it was read with the light profile. No farm is needed.
BeforeAll {
    $repoRoot   = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path -Path $repoRoot -ChildPath 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Get-Signal {
        param ([object]$Record)
        @(& $script:Module { param ($Item) Get-SPSInventorySiteSignal -Record $Item } $Record)
    }
}

Describe 'Get-SPSInventorySiteSignal and the light profile' {
    It 'shows the scan profile of a site collection that was read with the light profile, with the signals that were not collected' {
        $record = [PSCustomObject]@{
            ScanProfile = 'Light'; FileVersionCount = $null; FileVersionExamples = $null; CheckedOutFileCount = 4; CheckedOutFileExamples = 'Docs (4)'
            NotCollectedSignals = 'FileVersionCount'
        }

        $signals = Get-Signal -Record $record
        $profile = @($signals | Where-Object Label -eq 'Scan profile')

        $profile | Should -HaveCount 1
        $profile[0].Value | Should -Be 'Light'
        $profile[0].Detail | Should -Match 'LightScan\.Exclude'
        ($signals | Where-Object Label -eq 'High-version files').Value | Should -Be 'Not collected'
    }

    It 'shows nothing for the full profile, an empty one, or a record that has none: <Name>' -ForEach @(
        @{ Name = 'Full'; Profile = 'Full' }
        @{ Name = 'empty'; Profile = '' }
        @{ Name = 'null'; Profile = $null }
    ) {
        $signals = Get-Signal -Record ([PSCustomObject]@{ ScanProfile = $Profile; CheckedOutFileCount = 1; CheckedOutFileExamples = 'Docs (1)' })

        @($signals | Where-Object Label -eq 'Scan profile') | Should -HaveCount 0
    }

    It 'shows nothing for a record that has no ScanProfile column' {
        $signals = Get-Signal -Record ([PSCustomObject]@{ CheckedOutFileCount = 1; CheckedOutFileExamples = 'Docs (1)' })

        @($signals | Where-Object Label -eq 'Scan profile') | Should -HaveCount 0
    }

    It 'puts the scan profile after the volume signals and before the completeness of the inventory' {
        $record = [PSCustomObject]@{ ScanProfile = 'Light'; LargeExcelFileCount = 2; LargeExcelFileExamples = 'a.xlsx'; SiteInventoryComplete = $false }

        $label = @(Get-Signal -Record $record).Label

        $label.IndexOf('Large Excel files') | Should -BeGreaterOrEqual 0
        $label.IndexOf('Scan profile') | Should -BeGreaterThan $label.IndexOf('Large Excel files')
        $label.IndexOf('Site inventory incomplete') | Should -BeGreaterThan $label.IndexOf('Scan profile')
    }
}

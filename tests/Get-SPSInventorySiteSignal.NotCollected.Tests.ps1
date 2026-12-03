# The detail of a site collection says "Not collected" for a signal that nobody collected. No farm is needed.
BeforeAll {
    $repoRoot   = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path -Path $repoRoot -ChildPath 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Get-Signal {
        param ([object]$Record)
        @(& $script:Module { param ($Item) Get-SPSInventorySiteSignal -Record $Item } $Record)
    }
}

Describe 'Get-SPSInventorySiteSignal and the signals that were not collected' {
    It 'shows "Not collected" for a skipped signal, and the figure of the signals that were collected' {
        $record = [PSCustomObject]@{
            FileVersionCount = $null; FileVersionExamples = $null; CheckedOutFileCount = 4; CheckedOutFileExamples = 'Docs (4)'
            AudienceTargetedListCount = $null; AudienceTargetedItemCount = $null; AudienceTargetedExamples = $null
            NotCollectedSignals = 'FileVersionCount; AudienceTargetedListCount; AudienceTargetedItemCount'
        }

        $signals = Get-Signal -Record $record

        ($signals | Where-Object Label -eq 'High-version files').Value | Should -Be 'Not collected'
        ($signals | Where-Object Label -eq 'Audience-targeted items').Value | Should -Be 'Not collected'
        ($signals | Where-Object Label -eq 'Checked-out files').Value | Should -Be '4'
    }

    It 'shows nothing for a signal at 0 or a record without the column, as before' {
        $record = [PSCustomObject]@{ FileVersionCount = 0; CheckedOutFileCount = 0 }

        Get-Signal -Record $record | Should -HaveCount 0
        Get-Signal -Record ([PSCustomObject]@{ FileVersionCount = 0; NotCollectedSignals = '' }) | Should -HaveCount 0
    }
}

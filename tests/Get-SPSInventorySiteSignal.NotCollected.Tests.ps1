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

    It 'shows "Not collected" for the workflows of a platform whose two counts were not collected' {
        $record = [PSCustomObject]@{
            Workflow2013Count = $null; Workflow2013RunningInstanceCount = $null; Workflow2010Count = 0
            NotCollectedSignals = 'Workflow2013Count; Workflow2013RunningInstanceCount'
        }

        $signals = Get-Signal -Record $record

        $signals | Should -HaveCount 1
        $signals[0].Label | Should -Be 'Workflow 2013'
        $signals[0].Value | Should -Be 'Not collected'
    }

    It 'keeps the count that was collected when only the other count of the workflows was not' {
        $running = Get-Signal -Record ([PSCustomObject]@{ Workflow2013Count = 3; Workflow2013RunningInstanceCount = $null; NotCollectedSignals = 'Workflow2013RunningInstanceCount' })
        $defined = Get-Signal -Record ([PSCustomObject]@{ Workflow2013Count = $null; Workflow2013RunningInstanceCount = 2; NotCollectedSignals = 'Workflow2013Count' })
        $none = Get-Signal -Record ([PSCustomObject]@{ Workflow2013Count = 0; Workflow2013RunningInstanceCount = $null; NotCollectedSignals = 'Workflow2013RunningInstanceCount' })

        $running[0].Value | Should -Be '3 workflow(s), running instances not collected'
        $defined[0].Value | Should -Be 'workflows not collected, 2 running instance(s)'
        $none[0].Value | Should -Be 'running instances not collected'
    }

    It 'does not change the workflows of 2010, or a platform whose counts were collected' {
        $record = [PSCustomObject]@{
            Workflow2010Count = 2; Workflow2010RunningInstanceCount = 1; Workflow2010Examples = 'Approval (Docs, 1 running)'
            Workflow2013Count = 4; Workflow2013RunningInstanceCount = 0; NotCollectedSignals = 'FileVersionCount'
        }

        $signals = Get-Signal -Record $record

        ($signals | Where-Object Label -eq 'Workflow 2010').Value | Should -Be '2 workflow(s), 1 running instance(s)'
        ($signals | Where-Object Label -eq 'Workflow 2010').Detail | Should -Be 'Approval (Docs, 1 running)'
        ($signals | Where-Object Label -eq 'Workflow 2013').Value | Should -Be '4 workflow(s)'
    }

    It 'shows nothing for a signal at 0 or a record without the column, as before' {
        $record = [PSCustomObject]@{ FileVersionCount = 0; CheckedOutFileCount = 0 }

        Get-Signal -Record $record | Should -HaveCount 0
        Get-Signal -Record ([PSCustomObject]@{ FileVersionCount = 0; NotCollectedSignals = '' }) | Should -HaveCount 0
    }
}

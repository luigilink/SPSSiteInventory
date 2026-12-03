# A signal that was not collected is not a 0: the score does not count it and the reasons say so. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    $script:Scoring = @{
        Weights = @{ FileVersionCount = 2; CheckedOutFileCount = 0; Workflow2010Count = 3 }
        Thresholds = @{ Moderate = 1.0; Complex = 6.0 }
        BlockingSignals = @('HtmlFileCount')
    }
}

Describe 'Measure-SPSSiteComplexity and the signals that were not collected' {
    It 'changes nothing when no signal was collected as not collected' {
        $signals = @{ FileVersionCount = 1; Workflow2010Count = 1 }

        $without = Measure-SPSSiteComplexity -Signals $signals -Scoring $script:Scoring
        $withEmpty = Measure-SPSSiteComplexity -Signals ($signals + @{ NotCollectedSignals = '' }) -Scoring $script:Scoring

        $without.Score | Should -Be 5
        $withEmpty.Score | Should -Be 5
        @($withEmpty.Reasons) | Should -Be @($without.Reasons)
        ($without.Reasons -join ';') | Should -Not -Match 'not collected'
    }

    It 'says in the reasons that a signal that has a weight, or is blocking, was not counted, and adds nothing for it' {
        $signals = @{ FileVersionCount = $null; Workflow2010Count = 1; HtmlFileCount = $null; CheckedOutFileCount = $null; NotCollectedSignals = 'FileVersionCount; CheckedOutFileCount; HtmlFileCount' }

        $result = Measure-SPSSiteComplexity -Signals $signals -Scoring $script:Scoring

        $result.Score | Should -Be 3
        $result.Category | Should -Be 2
        $result.Reasons | Should -Contain 'not collected: FileVersionCount (not scored)'
        $result.Reasons | Should -Contain 'not collected: HtmlFileCount (not scored)'
        $result.Reasons | Should -Not -Contain 'not collected: CheckedOutFileCount (not scored)'
        ($result.Reasons -join ';') | Should -Not -Match 'blocking'
    }
}

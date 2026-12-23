# Behavior tests for Get-SPSCollectorOption and the helpers of the signals that were not collected (pure, no farm needed).
BeforeAll {
    $repoRoot   = Split-Path -Path $PSScriptRoot -Parent
    $modulePath = Join-Path -Path $repoRoot -ChildPath 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1'
    Import-Module -Name $modulePath -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Get-Option {
        param ([object]$Settings, [object]$Scoring = $null, [switch]$NoSettings)
        if ($NoSettings) {
            & $script:Module { Get-SPSCollectorOption }
        }
        else {
            & $script:Module { param ($Section, $Score) Get-SPSCollectorOption -Settings $Section -Scoring $Score } $Settings $Scoring
        }
    }
}

Describe 'Get-SPSCollectorOption' {
    It 'skips nothing by default, when there is no section, an empty one, no value or a null list' {
        foreach ($option in @((Get-Option -NoSettings), (Get-Option -Settings $null), (Get-Option -Settings @{}), (Get-Option -Settings @{ Exclude = $null }), (Get-Option -Settings @{ Exclude = @() }))) {
            $option.Exclude | Should -HaveCount 0
            $option.NotCollected | Should -HaveCount 0
            $option.Column | Should -HaveCount 0
            $option.ScoredNotCollected | Should -HaveCount 0
        }
    }

    It 'gives the signals and the columns to empty, in the order of the catalog, without repeats, whatever the case' {
        $option = Get-Option -Settings @{ Exclude = @('checkedoutfilecount', ' FileVersionCount ', 'CheckedOutFileCount') }

        $option.Exclude | Should -Be @('FileVersionCount', 'CheckedOutFileCount')
        $option.NotCollected | Should -Be @('FileVersionCount', 'CheckedOutFileCount')
        $option.Column | Should -Be @('FileVersionCount', 'FileVersionExamples', 'CheckedOutFileCount', 'CheckedOutFileExamples')
    }

    It 'accepts a single name, and skips both audience counts whichever of the two names is given' {
        (Get-Option -Settings @{ Exclude = 'SiteNotebookCount' }).NotCollected | Should -Be @('SiteNotebookCount')
        foreach ($name in 'AudienceTargetedListCount', 'AudienceTargetedItemCount') {
            $option = Get-Option -Settings @{ Exclude = @($name) }
            $option.NotCollected | Should -Be @('AudienceTargetedListCount', 'AudienceTargetedItemCount')
            $option.Column | Should -Contain 'AudienceTargetedExamples'
        }
    }

    It 'rejects a mandatory signal, saying that it is mandatory: <Name>' -ForEach @(
        @{ Name = 'Workflow2010Count' }
        @{ Name = 'InfoPathFormCount' }
        @{ Name = 'infopathformcount' }
    ) {
        { Get-Option -Settings @{ Exclude = @('FileVersionCount', $Name) } } | Should -Throw -ExpectedMessage '*Collectors.Exclude cannot skip *: it is mandatory*'
    }

    It 'rejects a name that is not a collector that can be skipped, listing the ones that can: <Name>' -ForEach @(
        @{ Name = 'FileVersionCounts' }
        @{ Name = 'SiteLockState' }
    ) {
        { Get-Option -Settings @{ Exclude = @($Name) } } | Should -Throw -ExpectedMessage "*Collectors.Exclude names '$Name', which is not a collector that can be skipped*FileVersionCount, CheckedOutFileCount*"
    }

    It 'names the setting that holds the list in its messages: Collectors.Exclude by default, and the one that it is given' {
        { Get-Option -Settings @{ Exclude = 5 } } | Should -Throw -ExpectedMessage 'Collectors.Exclude must be a list of signal names*'
        { Get-Option -Settings @{ Exclude = @('Workflow2010Count') } } | Should -Throw -ExpectedMessage 'Collectors.Exclude cannot skip Workflow2010Count*'
        { Get-Option -Settings @{ Exclude = @('Nope') } } | Should -Throw -ExpectedMessage "Collectors.Exclude names 'Nope'*"
        { & $script:Module { param ($Section) Get-SPSCollectorOption -Settings $Section -SettingName 'LightScan.Exclude' } @{ Exclude = 5 } } | Should -Throw -ExpectedMessage 'LightScan.Exclude must be a list of signal names*'
        { & $script:Module { param ($Section) Get-SPSCollectorOption -Settings $Section -SettingName 'LightScan.Exclude' } @{ Exclude = @('InfoPathFormCount') } } | Should -Throw -ExpectedMessage 'LightScan.Exclude cannot skip InfoPathFormCount*'
        { & $script:Module { param ($Section) Get-SPSCollectorOption -Settings $Section -SettingName 'LightScan.Exclude' } @{ Exclude = @('Nope') } } | Should -Throw -ExpectedMessage "LightScan.Exclude names 'Nope'*"
    }

    It 'rejects a value that is not a list of names, and a setting other than Exclude' {
        foreach ($bad in @(5, $true, @{ A = 1 }, @('FileVersionCount', 3), @('FileVersionCount', ''))) {
            { Get-Option -Settings @{ Exclude = $bad } } | Should -Throw -ExpectedMessage '*Collectors.Exclude must be a list of signal names*'
        }
        { Get-Option -Settings @{ Excludes = @('FileVersionCount') } } | Should -Throw -ExpectedMessage '*Collectors.Excludes is not a setting of the Collectors section*'
    }

    It 'tells which skipped signals have a weight or are blocking, when the scoring is given' {
        $scoring = @{
            Weights = @{ FileVersionCount = 0.02; CheckedOutFileCount = 0; SiteNotebookCount = 0.5 }
            BlockingSignals = @('HtmlFileCount')
        }

        $option = Get-Option -Settings @{ Exclude = @('FileVersionCount', 'CheckedOutFileCount', 'HtmlFileCount', 'LargeExcelFileCount') } -Scoring $scoring

        $option.ScoredNotCollected | Should -Be @('FileVersionCount', 'HtmlFileCount')
        (Get-Option -Settings @{ Exclude = @('FileVersionCount') }).ScoredNotCollected | Should -HaveCount 0
    }
}

Describe 'Add-SPSNotCollectedSignal and Get-SPSNotCollectedSignalName' {
    It 'empties the signals and their columns, and names them once, in the order they were given' {
        $signals = & $script:Module {
            $table = @{ NotCollectedSignals = ''; A = 0; AExamples = 'x'; B = 3; Other = 1 }
            Add-SPSNotCollectedSignal -Signals $table -Name 'A' -Column 'AExamples'
            Add-SPSNotCollectedSignal -Signals $table -Name 'B', 'A'
            $table
        }

        $signals.A | Should -BeNullOrEmpty
        $signals.AExamples | Should -BeNullOrEmpty
        $signals.B | Should -BeNullOrEmpty
        $signals.Other | Should -Be 1
        $signals.NotCollectedSignals | Should -BeExactly 'A; B'
    }

    It 'reads the names like the lower bounds: trimmed, without empty names or repeats, and nothing for a missing value' {
        $read = { param ($Text) @(& $script:Module { param ($Value) Get-SPSNotCollectedSignalName -Value $Value } $Text) }

        (& $read ' A ; ;B;A') | Should -Be @('A', 'B')
        (& $read '') | Should -HaveCount 0
        (& $read $null) | Should -HaveCount 0
    }
}

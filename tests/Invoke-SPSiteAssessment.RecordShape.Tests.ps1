# The inventory record is what the CSV, the JSON and the HTML report show. A signal that is scored
# but is not a field of the record cannot be filtered, sorted or checked: these tests keep that from happening again.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    # The fields of the record, read from the code that builds it: once for an assessed site, once for a failed assessment.
    $assessment = Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/Private/Invoke-SPSiteAssessment.ps1'
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($assessment, [ref]$null, [ref]$null)
    $tables = $ast.FindAll({ param ($node) $node -is [System.Management.Automation.Language.HashtableAst] }, $true)
    $script:Record = @()
    foreach ($table in $tables) {
        $keys = @($table.KeyValuePairs | ForEach-Object { [System.String]$_.Item1.Value })
        if ($keys -contains 'AssessmentStatus' -and $keys -contains 'Score' -and $keys -contains 'Workflow2010Count') {
            $script:Record += , $keys
        }
    }

    $script:Settings = Get-SPSInventorySetting -Path (Join-Path $repoRoot 'src/config/inventory-settings.example.psd1')
    $script:OnPremSettings = Get-SPSInventorySetting -Path (Join-Path $repoRoot 'src/config/inventory-settings.onprem.example.psd1')
    $script:Usage = Get-Content -Path (Join-Path $repoRoot 'wiki/Usage.md') -Raw
    $script:Configuration = Get-Content -Path (Join-Path $repoRoot 'wiki/Configuration.md') -Raw
    $script:ClassicSignal = @('UsesCustomFarmFeature', 'SandboxSolutions', 'CustomMasterPage', 'EventReceivers', 'EventReceiverExamples', 'Workflow2010Examples', 'UniquePermissionsCount')
    $script:ModernReadinessSignal = @(
        'AlternateCssUrlCount', 'AlternateCssUrlExamples', 'XsltListViewCount', 'XsltListViewExamples',
        'ScriptWebPartCount', 'ScriptWebPartExamples', 'ClassicExperienceOptOutCount', 'ClassicExperienceOptOutExamples',
        'ClassicExperienceListCount', 'ClassicExperienceListExamples', 'ModernBlockerCount', 'ModernBlockers'
    )
}

Describe 'The inventory record' {
    It 'is built in two places, for an assessed site and for a failed assessment' {
        $script:Record | Should -HaveCount 2
        $script:Record[0].Count | Should -BeGreaterThan 50
    }

    It 'has the same fields when the assessment failed, so that the columns of the CSV line up' {
        $assessed = @($script:Record[0] | Sort-Object)
        $failed = @($script:Record[1] | Sort-Object)

        @($assessed | Where-Object { $failed -notcontains $_ }) | Should -BeNullOrEmpty
        @($failed | Where-Object { $assessed -notcontains $_ }) | Should -BeNullOrEmpty
    }

    It 'has a field for every signal that the example configuration weights' {
        foreach ($signal in $script:Settings.Scoring.Weights.Keys) {
            $script:Record[0] | Should -Contain $signal -Because "the example configuration weights $signal, so a report must show it"
        }
    }

    It 'has a field for every blocking signal of the example configuration' {
        foreach ($signal in $script:Settings.Scoring.BlockingSignals) {
            $script:Record[0] | Should -Contain $signal -Because "the example configuration blocks on $signal, so a report must show it"
        }
    }

    It 'has a field for every signal that the on-premises example configuration weights or blocks on' {
        foreach ($signal in @($script:OnPremSettings.Scoring.Weights.Keys) + @($script:OnPremSettings.Scoring.BlockingSignals)) {
            $script:Record[0] | Should -Contain $signal -Because "the on-premises example configuration scores $signal, so a report must show it"
        }
    }

    It 'has a field for each classic customization signal, which were scored from 1.0.0 without being fields' {
        foreach ($signal in $script:ClassicSignal) {
            $script:Record[0] | Should -Contain $signal
            $script:Record[1] | Should -Contain $signal
        }
    }

    It 'documents each classic customization signal in the usage page' {
        foreach ($signal in $script:ClassicSignal) {
            $script:Usage | Should -Match ('\| `{0}` \|' -f $signal) -Because "$signal must be documented"
        }
    }

    It 'names the signals of the capped scans in the order of the scans, and each one is a field of the record' {
        $customization = Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'src/Modules/SPSSiteInventory.Common/Public/Get-SPSSiteCustomization.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($customization, [ref]$null, [ref]$null)
        $assignment = @($ast.FindAll({ param ($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq '$signals.LowerBoundSignals' }, $true))
        $assignment | Should -HaveCount 1
        $name = @($assignment[0].FindAll({ param ($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $node.Parent -is [System.Management.Automation.Language.ArrayLiteralAst] }, $true) | ForEach-Object { [System.String]$_.Value })

        $name | Should -Be @('CheckedOutFileCount', 'FileVersionCount', 'PublishingPageLayoutCount', 'ScriptWebPartCount', 'HtmlFileCount', 'LargeExcelFileCount', 'AudienceTargetedListCount', 'AudienceTargetedItemCount', 'SiteNotebookCount')
        foreach ($signal in $name) {
            $script:Record[0] | Should -Contain $signal -Because "$signal is named in LowerBoundSignals, so it must be a field of the record"
        }
    }

    It 'has a field for the scan profile, in both records, and documents it in the usage page, and the light scan in the configuration page' {
        $script:Record[0] | Should -Contain 'ScanProfile'
        $script:Record[1] | Should -Contain 'ScanProfile'
        $script:Usage | Should -Match '(?m)^\| `ScanProfile` \|'
        $script:Configuration | Should -Match '(?m)^## LightScan section'
        $script:Configuration | Should -Match '(?m)^\| `LightScan` \|'
    }

    It 'has a field for the signals whose count is a lower bound, in both records, and documents it in the usage page' {
        $script:Record[0] | Should -Contain 'LowerBoundSignals'
        $script:Record[1] | Should -Contain 'LowerBoundSignals'
        $script:Usage | Should -Match '(?m)^\| `LowerBoundSignals` \|'
    }

    It 'has a field for the large Excel files, in both records, documents it and keeps it out of the score of both examples' {
        foreach ($signal in @('LargeExcelFileCount', 'LargeExcelFileExamples')) {
            $script:Record[0] | Should -Contain $signal
            $script:Record[1] | Should -Contain $signal
            $script:Usage | Should -Match ('(?m)^\| [^|]*`{0}`' -f $signal)
        }
        $script:Settings.Scoring.Weights['LargeExcelFileCount'] | Should -Be 0
        $script:OnPremSettings.Scoring.Weights['LargeExcelFileCount'] | Should -Be 0
        $script:Settings.LargeContentThresholds.LargeExcelFileSizeMB | Should -Be 10
        $script:OnPremSettings.LargeContentThresholds.LargeExcelFileSizeMB | Should -Be 10
        $script:Settings.LargeContentThresholds.MaxItemsForExcelFileScanPerLibrary | Should -Be 2000
    }

    It 'has a field for the audience targeting, the site notebooks and the customized profile page, in both records, documents them and keeps them out of the score of both examples' {
        foreach ($signal in @('AudienceTargetedListCount', 'AudienceTargetedItemCount', 'AudienceTargetedExamples', 'SiteNotebookCount', 'SiteNotebookExamples')) {
            $script:Record[0] | Should -Contain $signal
            $script:Record[1] | Should -Contain $signal
            $script:Usage | Should -Match ('(?m)^\| [^|]*`{0}`' -f $signal)
        }
        foreach ($signal in @('CustomizedProfilePageCount', 'CustomizedProfilePageExamples')) {
            $script:Record[0] | Should -Contain $signal
            $script:Record[1] | Should -Contain $signal
            $script:Usage | Should -Match ('(?m)^\| [^|]*`{0}`' -f $signal)
        }
        foreach ($weight in @('AudienceTargetedItemCount', 'SiteNotebookCount', 'CustomizedProfilePageCount')) {
            $script:Settings.Scoring.Weights[$weight] | Should -Be 0 -Because $weight
            $script:OnPremSettings.Scoring.Weights[$weight] | Should -Be 0 -Because $weight
        }
        foreach ($example in @($script:Settings, $script:OnPremSettings)) {
            $example.LargeContentThresholds.MaxItemsForAudienceTargetingScanPerList | Should -Be 2000
            $example.LargeContentThresholds.MaxItemsForNotebookScanPerLibrary | Should -Be 2000
        }
    }

    It 'has a field for each modern-readiness signal, in both records' {
        foreach ($signal in $script:ModernReadinessSignal) {
            $script:Record[0] | Should -Contain $signal
            $script:Record[1] | Should -Contain $signal
        }
    }

    It 'documents each modern-readiness signal in the usage page' {
        foreach ($signal in $script:ModernReadinessSignal) {
            $script:Usage | Should -Match ('(?m)^\| [^|]*`{0}`' -f $signal) -Because "$signal must be documented"
        }
    }

    It 'weighs the modern-readiness signals in both example configurations, with the same keys' {
        foreach ($signal in @('AlternateCssUrlCount', 'XsltListViewCount', 'ScriptWebPartCount', 'ClassicExperienceOptOutCount', 'ClassicExperienceListCount', 'ModernBlockerCount')) {
            $script:Settings.Scoring.Weights.Keys | Should -Contain $signal
            $script:OnPremSettings.Scoring.Weights.Keys | Should -Contain $signal
        }
    }

    It 'does not weigh the aggregate of the modern blockers, which would count every blocker twice' {
        $script:Settings.Scoring.Weights['ModernBlockerCount'] | Should -Be 0
        $script:OnPremSettings.Scoring.Weights['ModernBlockerCount'] | Should -Be 0
    }

    It 'weighs the modern blockers more in the on-premises configuration than in the default one' {
        foreach ($signal in @('AlternateCssUrlCount', 'XsltListViewCount', 'ScriptWebPartCount')) {
            $script:OnPremSettings.Scoring.Weights[$signal] | Should -BeGreaterThan $script:Settings.Scoring.Weights[$signal]
        }
    }

    It 'has a field for the custom farm features, in both records, documents them and leaves them out of the score of both examples' {
        foreach ($signal in @('CustomFarmFeatureCount', 'CustomFarmFeatureSolutions', 'CustomFarmFeatureExamples')) {
            $script:Record[0] | Should -Contain $signal
            $script:Record[1] | Should -Contain $signal
            $script:Usage | Should -Match ('(?m)^\| [^|]*`{0}`' -f $signal) -Because "$signal must be documented"
            $script:Settings.Scoring.Weights.Keys | Should -Not -Contain $signal -Because 'the features are named, not scored: UsesCustomFarmFeature is what scores'
            $script:OnPremSettings.Scoring.Weights.Keys | Should -Not -Contain $signal
        }
    }
}

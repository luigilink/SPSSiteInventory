# Behavior tests for Get-SPSLightScanOption, the reader of the LightScan section of the settings (pure, no farm needed).
BeforeAll {
    $repoRoot   = Split-Path -Path $PSScriptRoot -Parent
    $modulePath = Join-Path -Path $repoRoot -ChildPath 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1'
    Import-Module -Name $modulePath -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Get-Option {
        param ([object]$Settings, [object]$Scoring = $null, [switch]$NoSettings)
        if ($NoSettings) {
            & $script:Module { Get-SPSLightScanOption }
        }
        else {
            & $script:Module { param ($Section, $Score) Get-SPSLightScanOption -Settings $Section -Scoring $Score } $Settings $Scoring
        }
    }
}

Describe 'Get-SPSLightScanOption' {
    It 'is off by default, when there is no section, an empty one or a null one' {
        foreach ($option in @((Get-Option -NoSettings), (Get-Option -Settings $null), (Get-Option -Settings @{}))) {
            $option.Enabled | Should -BeFalse
            $option.AboveSizeGB | Should -BeNullOrEmpty
            $option.Exclude | Should -HaveCount 0
            $option.NotCollected | Should -HaveCount 0
            $option.Column | Should -HaveCount 0
            $option.ScoredNotCollected | Should -HaveCount 0
        }
    }

    It 'gives the size and the collectors to skip, in the order of the catalog, without repeats, whatever the case' {
        $option = Get-Option -Settings @{ AboveSizeGB = 500; Exclude = @('checkedoutfilecount', ' FileVersionCount ', 'CheckedOutFileCount') }

        $option.Enabled | Should -BeTrue
        $option.AboveSizeGB | Should -Be 500
        $option.Exclude | Should -Be @('FileVersionCount', 'CheckedOutFileCount')
        $option.NotCollected | Should -Be @('FileVersionCount', 'CheckedOutFileCount')
        $option.Column | Should -Be @('FileVersionCount', 'FileVersionExamples', 'CheckedOutFileCount', 'CheckedOutFileExamples')
    }

    It 'reads the keys without regard to case, and accepts a single name' {
        $option = Get-Option -Settings @{ abovesizegb = 12.5; EXCLUDE = 'SiteNotebookCount' }

        $option.AboveSizeGB | Should -Be 12.5
        $option.Exclude | Should -Be @('SiteNotebookCount')
    }

    It 'accepts a size of any numeric type and gives it as a double: <Value>' -ForEach @(
        @{ Value = 500 }
        @{ Value = [long]500 }
        @{ Value = [decimal]500 }
        @{ Value = [single]500 }
        @{ Value = 500.0 }
    ) {
        $option = Get-Option -Settings @{ AboveSizeGB = $Value; Exclude = @('FileVersionCount') }

        $option.AboveSizeGB | Should -BeOfType [double]
        $option.AboveSizeGB | Should -Be 500
    }

    It 'accepts a size below 1 GB, which a lab needs' {
        (Get-Option -Settings @{ AboveSizeGB = 0.0005; Exclude = @('FileVersionCount') }).AboveSizeGB | Should -Be 0.0005
    }

    It 'skips both audience counts whichever of the two names is given' {
        foreach ($name in 'AudienceTargetedListCount', 'AudienceTargetedItemCount') {
            $option = Get-Option -Settings @{ AboveSizeGB = 1; Exclude = @($name) }

            $option.NotCollected | Should -Be @('AudienceTargetedListCount', 'AudienceTargetedItemCount')
        }
    }

    It 'tells which skipped signals have a weight or are blocking when Scoring is given, and none without it' {
        $scoring = @{ Weights = @{ FileVersionCount = 0.02; CheckedOutFileCount = 0 }; BlockingSignals = @('LargeExcelFileCount') }
        $section = @{ AboveSizeGB = 1; Exclude = @('FileVersionCount', 'CheckedOutFileCount', 'LargeExcelFileCount') }

        (Get-Option -Settings $section -Scoring $scoring).ScoredNotCollected | Should -Be @('FileVersionCount', 'LargeExcelFileCount')
        (Get-Option -Settings $section).ScoredNotCollected | Should -HaveCount 0
    }

    It 'rejects a setting that is not AboveSizeGB or Exclude, naming it and the settings' {
        { Get-Option -Settings @{ AboveSizeGB = 500; Exclude = @('FileVersionCount'); Above = 5 } } | Should -Throw -ExpectedMessage '*LightScan.Above is not a setting of the LightScan section*AboveSizeGB and Exclude*'
    }

    It 'rejects a section that has no size, or a null one' {
        { Get-Option -Settings @{ Exclude = @('FileVersionCount') } } | Should -Throw -ExpectedMessage '*LightScan.AboveSizeGB is missing*'
        { Get-Option -Settings @{ AboveSizeGB = $null; Exclude = @('FileVersionCount') } } | Should -Throw -ExpectedMessage '*LightScan.AboveSizeGB is missing*'
    }

    It 'rejects a size that is not a number greater than 0: <Name>' -ForEach @(
        @{ Name = 'a string'; Value = '500' }
        @{ Name = 'a boolean'; Value = $true }
        @{ Name = 'a list'; Value = @(500) }
        @{ Name = 'zero'; Value = 0 }
        @{ Name = 'a negative number'; Value = -5 }
        @{ Name = 'NaN'; Value = [double]::NaN }
        @{ Name = 'infinity'; Value = [double]::PositiveInfinity }
    ) {
        { Get-Option -Settings @{ AboveSizeGB = $Value; Exclude = @('FileVersionCount') } } | Should -Throw -ExpectedMessage '*LightScan.AboveSizeGB must be a number greater than 0*'
    }

    It 'rejects a section that has no list of collectors, a null one or an empty one' -ForEach @(
        @{ Section = @{ AboveSizeGB = 500 } }
        @{ Section = @{ AboveSizeGB = 500; Exclude = $null } }
        @{ Section = @{ AboveSizeGB = 500; Exclude = @() } }
    ) {
        { Get-Option -Settings $Section } | Should -Throw -ExpectedMessage '*LightScan.Exclude must name at least one collector*'
    }

    It 'rejects a list that is not names, naming LightScan.Exclude and not Collectors.Exclude' -ForEach @(
        @{ Bad = 5 }
        @{ Bad = $true }
        @{ Bad = @{ A = 1 } }
        @{ Bad = @('FileVersionCount', 3) }
        @{ Bad = @('FileVersionCount', '') }
    ) {
        { Get-Option -Settings @{ AboveSizeGB = 500; Exclude = $Bad } } | Should -Throw -ExpectedMessage '*LightScan.Exclude must be a list of signal names*'
    }

    It 'rejects a collector that cannot be skipped, saying that it is mandatory or listing the ones that can' {
        { Get-Option -Settings @{ AboveSizeGB = 500; Exclude = @('InfoPathFormCount') } } | Should -Throw -ExpectedMessage '*LightScan.Exclude cannot skip InfoPathFormCount: it is mandatory*'
        { Get-Option -Settings @{ AboveSizeGB = 500; Exclude = @('FileVersionCounts') } } | Should -Throw -ExpectedMessage "*LightScan.Exclude names 'FileVersionCounts', which is not a collector that can be skipped*FileVersionCount, CheckedOutFileCount*"
    }
}

# Behavior tests for the custom farm features of Invoke-SPSiteAssessment: the catalog that goes to the collector, the columns of the record and the
# rows of all the site collections. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function global:Get-SPSite {
        param ($Identity)
        throw 'Unmocked SharePoint call'
    }
}

Describe 'Invoke-SPSiteAssessment custom farm features' {
    It 'puts the catalog after the parameters that it already had, because none has a position and they are positional in the order of declaration' {
        $name = InModuleScope SPSSiteInventory.Common {
            $common = @('Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction', 'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable', 'WhatIf', 'Confirm')
            @((Get-Command -Name Invoke-SPSiteAssessment).Parameters.Keys | Where-Object { $common -notcontains $_ })
        }
        $before = @('Inventory', 'CustomFeatureId', 'FullTrustFeatureId', 'Scoring', 'LargeContentThresholds', 'PermissionLevels', 'SharePointAlertSettings', 'TargetMode', 'SolutionAssemblyIndex', 'ExcludedCollector', 'IgnoredEventReceiverAssembly')

        @($name[0..($before.Count - 1)]) | Should -BeExactly $before
        $name[$before.Count] | Should -BeExactly 'CustomFeatureCatalog'
    }

    It 'puts the light scan section after the catalog, as the last parameter, for the same reason' {
        $name = InModuleScope SPSSiteInventory.Common {
            $common = @('Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction', 'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable', 'WhatIf', 'Confirm')
            @((Get-Command -Name Invoke-SPSiteAssessment).Parameters.Keys | Where-Object { $common -notcontains $_ })
        }

        $name[$name.Count - 2] | Should -BeExactly 'CustomFeatureCatalog'
        $name[$name.Count - 1] | Should -BeExactly 'LightScan'
    }

    BeforeEach {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                param ($Identity)
                if ($Identity -match '/denied$') { throw 'Access denied' }
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSSiteCustomization {
                param ($Site)
                $row = [PSCustomObject]@{
                    SiteUrl = $Site.Url; FeatureId = '11111111-1111-1111-1111-111111111111'; FeatureName = 'Contoso.HomePage'; FeatureTitle = 'Contoso home page'
                    Scope = 'Web'; SolutionName = 'contoso.intranet.wsp'; IsFullTrust = $false; ActivationCount = 4; FirstWebUrl = $Site.Url
                }
                @{
                    UsesCustomFarmFeature = $true
                    CustomFarmFeatureCount = 1
                    CustomFarmFeatureSolutions = 'contoso.intranet.wsp'
                    CustomFarmFeatureExamples = 'Contoso home page (Web scope, 4 web(s), solution contoso.intranet.wsp)'
                    CustomFarmFeatures = @($row)
                    CustomizationInventoryComplete = $true
                    ContentTypeInventoryComplete = $true
                }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
        }
    }

    It 'gives the catalog to the collector of every site, and none when there is none' {
        InModuleScope SPSSiteInventory.Common {
            $catalog = @{ '11111111-1111-1111-1111-111111111111' = [PSCustomObject]@{ FeatureTitle = 'Contoso home page' } }
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/last'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            $scoring = @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring -CustomFeatureCatalog $catalog
            Should -Invoke Get-SPSSiteCustomization -Times 2 -Exactly -ParameterFilter { $null -ne $CustomFeatureCatalog -and $CustomFeatureCatalog.ContainsKey('11111111-1111-1111-1111-111111111111') }

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring
            Should -Invoke Get-SPSSiteCustomization -Times 2 -Exactly -ParameterFilter { $null -eq $CustomFeatureCatalog }
        }
    }

    It 'gives the count, the solutions and the examples of the features in the record of each site, and keeps them null for a site that failed' {
        $result = InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        $result.Inventory[0].CustomFarmFeatureCount | Should -Be 1
        $result.Inventory[0].CustomFarmFeatureSolutions | Should -Be 'contoso.intranet.wsp'
        $result.Inventory[0].CustomFarmFeatureExamples | Should -Be 'Contoso home page (Web scope, 4 web(s), solution contoso.intranet.wsp)'
        $result.Inventory[1].AssessmentStatus | Should -Be 'Failed'
        foreach ($name in 'CustomFarmFeatureCount', 'CustomFarmFeatureSolutions', 'CustomFarmFeatureExamples') {
            @($result.Inventory[1].PSObject.Properties.Name) | Should -Contain $name
            $result.Inventory[1].$name | Should -BeNullOrEmpty
        }
    }

    It 'returns the feature rows of all the sites that were assessed, in the order of the sites' {
        $result = InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/last'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        @($result.CustomFarmFeatures | ForEach-Object { $_.SiteUrl }) | Should -Be @('https://intranet/sites/first', 'https://intranet/sites/last')
        @($result.CustomFarmFeatures | ForEach-Object { $_.ActivationCount }) | Should -Be @(4, 4)
    }

    It 'returns no row for sites that have none' {
        $result = InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSSiteCustomization { @{ CustomFarmFeatureCount = 0; CustomizationInventoryComplete = $true; ContentTypeInventoryComplete = $true } }
            Invoke-SPSiteAssessment -Inventory @([PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }) -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        @($result.CustomFarmFeatures) | Should -HaveCount 0
    }

    It 'does not change the score, the category or the flags of a site because it lists the features' {
        $result = InModuleScope SPSSiteInventory.Common {
            $inventory = @([PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' })
            $scoring = @{ Weights = @{ UsesCustomFarmFeature = 2 }; Thresholds = @{}; BlockingSignals = @() }
            $with = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring
            Mock Get-SPSSiteCustomization { @{ UsesCustomFarmFeature = $true; CustomizationInventoryComplete = $true; ContentTypeInventoryComplete = $true } }
            $without = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring
            [PSCustomObject]@{ With = $with.Inventory[0]; Without = $without.Inventory[0] }
        }

        $result.With.Score | Should -Be $result.Without.Score
        $result.With.CategoryName | Should -Be $result.Without.CategoryName
        $result.With.UsesCustomFarmFeature | Should -Be $result.Without.UsesCustomFarmFeature
    }
}

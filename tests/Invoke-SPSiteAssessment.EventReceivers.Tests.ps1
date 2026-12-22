# Behavior tests for the event receiver detail of Invoke-SPSiteAssessment: the rows of every site, the examples in the record
# and the index of the packages that goes to the collector. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function global:Get-SPSite {
        param ($Identity)
        throw 'Unmocked SharePoint call'
    }
}

Describe 'Invoke-SPSiteAssessment event receivers' {
    It 'keeps the parameters that it already had where they were, and puts the new one after them, because none has a position and they are positional in the order of declaration' {
        $name = InModuleScope SPSSiteInventory.Common {
            $common = @('Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction', 'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable', 'WhatIf', 'Confirm')
            @((Get-Command -Name Invoke-SPSiteAssessment).Parameters.Keys | Where-Object { $common -notcontains $_ })
        }
        $before = @('Inventory', 'CustomFeatureId', 'FullTrustFeatureId', 'Scoring', 'LargeContentThresholds', 'PermissionLevels', 'SharePointAlertSettings', 'TargetMode')

        @($name[0..($before.Count - 1)]) | Should -BeExactly $before
        $name[$before.Count] | Should -BeExactly 'SolutionAssemblyIndex'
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
                $row = [PSCustomObject]@{ SiteUrl = $Site.Url; Assembly = 'Contoso.Intranet, Version=1.0.0.0, Culture=neutral, PublicKeyToken=0123456789abcdef'; AssemblyName = 'Contoso.Intranet'; Class = 'Contoso.Intranet.ItemReceiver'; ReceiverCount = 3 }
                @{
                    EventReceivers = 3
                    EventReceiverExamples = ('Contoso.Intranet / Contoso.Intranet.ItemReceiver: 3 receiver(s) on 1 list(s) at {0}' -f $Site.Url)
                    EventReceiverClasses = @($row)
                    EventReceiverAssemblyTotals = @([PSCustomObject]@{ SiteUrl = $Site.Url; AssemblyName = 'Contoso.Intranet'; PublicKeyToken = '0123456789abcdef'; ReceiverCount = 3; Ignored = $false })
                    CustomizationInventoryComplete = $true
                    ContentTypeInventoryComplete = $true
                }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
        }
    }

    It 'gives the examples of each site in its record, and keeps them null for a site that failed' {
        $result = InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        $result.Inventory[0].EventReceivers | Should -Be 3
        $result.Inventory[0].EventReceiverExamples | Should -Be 'Contoso.Intranet / Contoso.Intranet.ItemReceiver: 3 receiver(s) on 1 list(s) at https://intranet/sites/first'
        $result.Inventory[1].AssessmentStatus | Should -Be 'Failed'
        $result.Inventory[1].EventReceiverExamples | Should -BeNullOrEmpty
    }

    It 'returns the totals by assembly of all the sites that were assessed, which the dominance of the farm is read from' {
        $result = InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/last'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        @($result.EventReceiverAssemblyTotals | ForEach-Object { $_.SiteUrl }) | Should -Be @('https://intranet/sites/first', 'https://intranet/sites/last')
        @($result.EventReceiverAssemblyTotals | ForEach-Object { $_.ReceiverCount }) | Should -Be @(3, 3)
    }

    It 'returns no total for sites that have none' {
        $result = InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSSiteCustomization { @{ EventReceivers = 0; CustomizationInventoryComplete = $true; ContentTypeInventoryComplete = $true } }
            Invoke-SPSiteAssessment -Inventory @([PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }) -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        @($result.EventReceiverAssemblyTotals) | Should -HaveCount 0
    }

    It 'returns the event receiver rows of all the sites that were assessed' {
        $result = InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/last'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        @($result.EventReceiverClasses | ForEach-Object { $_.SiteUrl }) | Should -Be @('https://intranet/sites/first', 'https://intranet/sites/last')
    }

    It 'returns no row for sites without rows' {
        $result = InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSSiteCustomization { @{ EventReceivers = 0; CustomizationInventoryComplete = $true; ContentTypeInventoryComplete = $true } }
            Invoke-SPSiteAssessment -Inventory @([PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }) -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        @($result.EventReceiverClasses) | Should -HaveCount 0
        $result.Inventory[0].EventReceiverExamples | Should -BeNullOrEmpty
    }

    It 'gives the index of the packages to the collector, and nothing when there is none' {
        InModuleScope SPSSiteInventory.Common {
            $index = @{ 'contoso.intranet' = @() }
            $inventory = @([PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' })
            $scoring = @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring -SolutionAssemblyIndex $index
            Should -Invoke Get-SPSSiteCustomization -Times 1 -Exactly -ParameterFilter { $null -ne $SolutionAssemblyIndex -and $SolutionAssemblyIndex.ContainsKey('contoso.intranet') }

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring
            Should -Invoke Get-SPSSiteCustomization -Times 1 -Exactly -ParameterFilter { $null -eq $SolutionAssemblyIndex }
        }
    }

    It 'gives the ignored assemblies to the collector of every site, and none when there is none' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/last'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            $scoring = @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring -IgnoredEventReceiverAssembly @('TrendMicro.PortalProtect.*')
            Should -Invoke Get-SPSSiteCustomization -Times 2 -Exactly -ParameterFilter { @($IgnoredEventReceiverAssembly).Count -eq 1 -and $IgnoredEventReceiverAssembly[0] -eq 'TrendMicro.PortalProtect.*' }

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring
            Should -Invoke Get-SPSSiteCustomization -Times 2 -Exactly -ParameterFilter { @($IgnoredEventReceiverAssembly).Count -eq 0 }
        }
    }

    It 'fails before it reads any site when an ignored assembly is not valid' -ForEach @(
        @{ Pattern = '*'; Message = '*a pattern made only of wildcards*' }
        @{ Pattern = 'Contoso.['; Message = '*which is not a valid pattern*' }
    ) {
        InModuleScope SPSSiteInventory.Common -Parameters @{ Pattern = $Pattern; Message = $Message } {
            $inventory = @([PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' })

            { Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() } -IgnoredEventReceiverAssembly @($Pattern) } | Should -Throw -ExpectedMessage $Message
            Should -Invoke Get-SPSite -Times 0 -Exactly
        }
    }

    It 'gives the number of ignored receivers of each site in its record, and keeps it null for a site that failed' {
        $result = InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSSiteCustomization {
                @{ EventReceivers = 1; IgnoredEventReceivers = 2; CustomizationInventoryComplete = $true; ContentTypeInventoryComplete = $true }
            }
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/first'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }
        }

        $result.Inventory[0].EventReceivers | Should -Be 1
        $result.Inventory[0].IgnoredEventReceivers | Should -Be 2
        $result.Inventory[1].AssessmentStatus | Should -Be 'Failed'
        $result.Inventory[1].IgnoredEventReceivers | Should -BeNullOrEmpty
        @($result.Inventory[1].PSObject.Properties.Name) | Should -Contain 'IgnoredEventReceivers'
    }
}

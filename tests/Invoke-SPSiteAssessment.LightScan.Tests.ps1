# The assessment reads a site collection that reaches the size of LightScan without the collectors of the section, says which
# profile each one was read with, and leaves every other site collection as it was. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function global:Get-SPSite {
        param ($Identity)
        throw 'Unmocked SharePoint call'
    }
}

Describe 'Invoke-SPSiteAssessment and the light profile' {
    BeforeEach {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                if ($Identity -match '/denied$') { throw 'Access denied' }
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSSiteCustomization {
                if ($Site.Url -match '/broken$') { throw 'The collector failed' }
                @{
                    ContentTypeInventoryComplete = $true
                    CustomizationInventoryComplete = $true
                    ContentTypes = @()
                    NotCollectedSignals = ($ExcludedCollector -join '; ')
                }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
        }
    }

    It 'reads the site collections that reach the size without the collectors of the section, in addition to the ones that are skipped everywhere' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/small'; Title = 'Small'; SizeGB = 5; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/edge'; Title = 'Edge'; SizeGB = 100; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/big'; Title = 'Big'; SizeGB = 3000; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            $scoring = @{ Weights = @{ FileVersionCount = 2 }; Thresholds = @{}; BlockingSignals = @() }
            $lightScan = @{ AboveSizeGB = 100; Exclude = @('FileVersionCount', 'CheckedOutFileCount') }

            $result = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring -ExcludedCollector @('LargeExcelFileCount') -LightScan $lightScan
            $small, $edge, $big = @($result.Inventory)

            Should -Invoke Get-SPSSiteCustomization -Times 1 -Exactly -ParameterFilter { $Site.Url -match '/small$' -and ($ExcludedCollector -join ',') -eq 'LargeExcelFileCount' }
            Should -Invoke Get-SPSSiteCustomization -Times 2 -Exactly -ParameterFilter { $Site.Url -match '/(edge|big)$' -and ($ExcludedCollector -join ',') -eq 'LargeExcelFileCount,FileVersionCount,CheckedOutFileCount' }
            $small.ScanProfile | Should -BeExactly 'Full'
            $edge.ScanProfile | Should -BeExactly 'Light'
            $big.ScanProfile | Should -BeExactly 'Light'
            $big.NotCollectedSignals | Should -BeExactly 'LargeExcelFileCount; FileVersionCount; CheckedOutFileCount'
            $small.NotCollectedSignals | Should -BeExactly 'LargeExcelFileCount'
            @($small, $edge, $big).AssessmentStatus | Should -Be @('Complete', 'Complete', 'Complete')
        }
    }

    It 'does not repeat a collector that is skipped everywhere and by the light profile' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @([PSCustomObject]@{ Url = 'https://intranet/sites/big'; Title = 'Big'; SizeGB = 500; SiteInventoryComplete = $true; SiteInventoryWarnings = '' })

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() } -ExcludedCollector @('FileVersionCount') -LightScan @{ AboveSizeGB = 100; Exclude = @('fileversioncount', 'CheckedOutFileCount') }

            Should -Invoke Get-SPSSiteCustomization -Times 1 -Exactly -ParameterFilter { ($ExcludedCollector -join ',') -eq 'FileVersionCount,CheckedOutFileCount' }
        }
    }

    It 'reads a site collection whose size is not known with the full profile, also when the light profile is on' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @([PSCustomObject]@{ Url = 'https://intranet/sites/unknown'; Title = 'Unknown'; SizeGB = $null; SiteInventoryComplete = $true; SiteInventoryWarnings = '' })

            $result = Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() } -LightScan @{ AboveSizeGB = 1; Exclude = @('FileVersionCount') }

            Should -Invoke Get-SPSSiteCustomization -Times 1 -Exactly -ParameterFilter { @($ExcludedCollector).Count -eq 0 }
            @($result.Inventory)[0].ScanProfile | Should -BeExactly 'Full'
        }
    }

    It 'changes nothing without a LightScan section, with an empty one or with a null one' -ForEach @(
        @{ Name = 'no section' }
        @{ Name = 'an empty section' }
        @{ Name = 'a null section' }
    ) {
        InModuleScope SPSSiteInventory.Common -Parameters @{ Name = $Name } {
            $inventory = @([PSCustomObject]@{ Url = 'https://intranet/sites/big'; Title = 'Big'; SizeGB = 99999; SiteInventoryComplete = $true; SiteInventoryWarnings = '' })
            $scoring = @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }

            $result = switch ($Name) {
                'no section' { Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring -ExcludedCollector @('FileVersionCount') }
                'an empty section' { Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring -ExcludedCollector @('FileVersionCount') -LightScan @{} }
                default { Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring -ExcludedCollector @('FileVersionCount') -LightScan $null }
            }

            Should -Invoke Get-SPSSiteCustomization -Times 1 -Exactly -ParameterFilter { ($ExcludedCollector -join ',') -eq 'FileVersionCount' }
            @($result.Inventory)[0].ScanProfile | Should -BeExactly 'Full'
        }
    }

    It 'keeps the profile of a site collection that failed once it was decided, and leaves it empty for a row that was not read' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/broken'; Title = 'Broken'; SizeGB = 400; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; Title = 'Denied'; SizeGB = 400; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ InventoryScope = 'WebApplication'; Url = 'https://intranet'; Title = ''; WebApp = 'Intranet'; SizeGB = $null; SiteInventoryComplete = $false; SiteInventoryWarnings = 'Enumeration failed' }
            )

            $result = Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() } -LightScan @{ AboveSizeGB = 100; Exclude = @('FileVersionCount') }
            $broken, $denied, $webApplication = @($result.Inventory)

            $broken.AssessmentStatus | Should -Be 'Failed'
            $broken.ScanProfile | Should -BeExactly 'Light'
            $denied.AssessmentStatus | Should -Be 'Failed'
            $denied.ScanProfile | Should -BeExactly ''
            $webApplication.ScanProfile | Should -BeExactly ''
            $broken.PSObject.Properties.Name | Should -Contain 'ScanProfile'
        }
    }

    It 'says in the line of the duration that a site collection was read with the light profile, and only then' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/small'; Title = 'Small'; SizeGB = 5; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/big'; Title = 'Big'; SizeGB = 3000; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() } -LightScan @{ AboveSizeGB = 100; Exclude = @('FileVersionCount') }

            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Message -cmatch '^Site collection 1/2 done in .+ \(Complete\): https://intranet/sites/small$' }
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Message -cmatch '^Site collection 2/2 done in .+ \(Complete, light scan\): https://intranet/sites/big$' }
        }
    }

    It 'rejects an invalid LightScan section before any site collection is read' -ForEach @(
        @{ Section = @{ AboveSizeGB = 100 }; Message = '*LightScan.Exclude must name at least one collector*' }
        @{ Section = @{ Exclude = @('FileVersionCount') }; Message = '*LightScan.AboveSizeGB is missing*' }
        @{ Section = @{ AboveSizeGB = 100; Exclude = @('InfoPathFormCount') }; Message = '*LightScan.Exclude cannot skip InfoPathFormCount*' }
    ) {
        InModuleScope SPSSiteInventory.Common -Parameters @{ Section = $Section; Message = $Message } {
            { Invoke-SPSiteAssessment -Inventory @() -Scoring @{ Weights = @{} } -LightScan $Section } | Should -Throw -ExpectedMessage $Message
            Should -Invoke Get-SPSite -Times 0 -Exactly
        }
    }
}

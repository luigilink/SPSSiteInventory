# The record names the signals that were not collected, the score says that it does not count them, and a site that failed has none. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function global:Get-SPSite {
        param ($Identity)
        throw 'Unmocked SharePoint call'
    }
}

Describe 'Invoke-SPSiteAssessment and the signals that were not collected' {
    It 'passes the skipped collectors to the collector, carries NotCollectedSignals into the record, and leaves it empty for a site that failed' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                if ($Identity -match '/denied$') { throw 'Access denied' }
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSSiteCustomization {
                @{
                    ContentTypeInventoryComplete = $true
                    CustomizationInventoryComplete = $true
                    ContentTypes = @()
                    FileVersionCount = $null
                    NotCollectedSignals = 'FileVersionCount'
                }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }

            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/plain'; Title = 'Plain'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; Title = 'Denied'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            $scoring = @{ Weights = @{ FileVersionCount = 2 }; Thresholds = @{}; BlockingSignals = @() }

            $result = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring -ExcludedCollector @('FileVersionCount')
            $plain, $failed = @($result.Inventory)

            Should -Invoke Get-SPSSiteCustomization -ParameterFilter { $ExcludedCollector -contains 'FileVersionCount' } -Times 1 -Exactly
            $plain.NotCollectedSignals | Should -BeExactly 'FileVersionCount'
            $plain.AssessmentStatus | Should -Be 'Complete'
            $plain.Reasons | Should -Match 'not collected: FileVersionCount \(not scored\)'
            $failed.AssessmentStatus | Should -Be 'Failed'
            $failed.PSObject.Properties.Name | Should -Contain 'NotCollectedSignals'
            $failed.NotCollectedSignals | Should -BeExactly ''
        }
    }

    It 'rejects a collector that cannot be skipped before any site collection is read' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite { throw 'must not be reached' }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }

            { Invoke-SPSiteAssessment -Inventory @() -Scoring @{ Weights = @{} } -ExcludedCollector @('InfoPathFormCount') } | Should -Throw -ExpectedMessage '*it is mandatory*'
            Should -Invoke Get-SPSite -Times 0 -Exactly
        }
    }
}

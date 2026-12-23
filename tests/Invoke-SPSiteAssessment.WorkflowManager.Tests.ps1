# The assessment says once for each web application that Workflow Manager could not be read, and says nothing when the SharePoint 2013
# workflow signals were collected or when a collector was skipped. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function global:Get-SPSite {
        param ($Identity)
        throw 'Unmocked SharePoint call'
    }
}

Describe 'Invoke-SPSiteAssessment and a Workflow Manager that cannot be read' {
    BeforeEach {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSSiteCustomization {
                $notCollected = switch -Regex ($Site.Url) {
                    '/unread' { 'Workflow2013Count; Workflow2013RunningInstanceCount' }
                    '/refused' { 'Workflow2013Count; Workflow2013RunningInstanceCount' }
                    '/running' { 'Workflow2013RunningInstanceCount' }
                    '/skipped' { 'FileVersionCount' }
                    default { '' }
                }
                @{
                    ContentTypeInventoryComplete = $true
                    CustomizationInventoryComplete = $true
                    ContentTypes = @()
                    NotCollectedSignals = $notCollected
                    WorkflowManagerNotConnected = ($Site.Url -match '/unread')
                }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
        }
    }

    It 'warns once for each web application whose Workflow Manager is not connected, and names the first site collection' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/unread1'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/unread2'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://my.contoso.com/personal/unread3'; WebApp = 'MySites'; WebAppUrl = 'https://my.contoso.com'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }

            Should -Invoke Add-SPSInventoryEvent -Times 2 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match 'Workflow Manager is not connected' }
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match "web application 'https://intranet' \(first seen on https://intranet/sites/unread1\)" }
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match "web application 'https://my\.contoso\.com' \(first seen on https://my\.contoso\.com/personal/unread3\)" }
        }
    }

    It 'says what it means: the workflows are not counted, the signals are not collected, which is not the same as 0, and how to count them' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @([PSCustomObject]@{ Url = 'https://intranet/sites/unread1'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' })

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }

            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter {
                $Level -eq 'Warning' -and
                $Message -match 'Workflow Manager is not connected, or not available, for the web application' -and
                $Message -match 'SharePoint 2013 workflows are not counted' -and
                $Message -match 'Workflow2013Count and Workflow2013RunningInstanceCount are not collected there' -and
                $Message -match 'which is not the same as 0' -and
                $Message -match 'Connect the web application to Workflow Manager to count them'
            }
        }
    }

    It 'says nothing when the signals were collected, when only the running instances were not, when a read failed on a site collection, or when the operator skipped a collector' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/read'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/running'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/refused'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/skipped'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )

            $result = Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }

            Should -Invoke Add-SPSInventoryEvent -Times 0 -Exactly -ParameterFilter { $Message -match 'Workflow Manager is not connected' }
            @($result.Inventory) | Should -HaveCount 4
        }
    }

    It 'names the web application by its name when the inventory has no URL for it, and as unknown when it has neither' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/unread1'; WebApp = 'Intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://other/sites/unread2'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )

            $null = Invoke-SPSiteAssessment -Inventory $inventory -Scoring @{ Weights = @{}; Thresholds = @{}; BlockingSignals = @() }

            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match "web application 'Intranet'" }
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match "web application '\(unknown\)'" }
        }
    }

    It 'does not change the rows: the status is complete and the score is not changed by a signal that was not collected' {
        InModuleScope SPSSiteInventory.Common {
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/unread1'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
                [PSCustomObject]@{ Url = 'https://intranet/sites/read'; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'; SiteInventoryComplete = $true; SiteInventoryWarnings = '' }
            )
            $scoring = @{ Weights = @{ Workflow2013Count = 1.5; Workflow2013RunningInstanceCount = 0.5 }; Thresholds = @{}; BlockingSignals = @() }

            $result = Invoke-SPSiteAssessment -Inventory $inventory -Scoring $scoring
            $unread, $read = @($result.Inventory)

            $unread.AssessmentStatus | Should -BeExactly 'Complete'
            $unread.NotCollectedSignals | Should -BeExactly 'Workflow2013Count; Workflow2013RunningInstanceCount'
            $unread.Score | Should -Be $read.Score
            $unread.Reasons | Should -Match 'not collected: Workflow2013Count \(not scored\)'
            $read.Reasons | Should -Not -Match 'not collected'
        }
    }
}

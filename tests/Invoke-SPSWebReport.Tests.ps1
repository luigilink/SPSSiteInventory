# The web report pass: it reads the webs of every site collection of the inventory, times each site collection and logs it, and warns when the rows
# do not match the number of webs that the inventory counted. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function global:Get-SPSite {
        param ($Identity)
        throw 'Unmocked SharePoint call'
    }
}

Describe 'Invoke-SPSWebReport' {
    It 'reads the webs of each site collection, in the order of the inventory, and gives all the rows' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSWebInventory {
                @(
                    [PSCustomObject]@{ SiteUrl = $Site.Url; WebUrl = $Site.Url; ScanSeconds = 0.1 }
                    [PSCustomObject]@{ SiteUrl = $Site.Url; WebUrl = $Site.Url + '/a'; ScanSeconds = 0.1 }
                )
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/a'; SubWebCount = 2 }
                [PSCustomObject]@{ Url = 'https://intranet/sites/b'; SubWebCount = 2 }
            )

            $result = Invoke-SPSWebReport -Inventory $inventory

            @($result.Webs | ForEach-Object { $_.WebUrl }) | Should -Be @('https://intranet/sites/a', 'https://intranet/sites/a/a', 'https://intranet/sites/b', 'https://intranet/sites/b/a')
            $result.SiteCollectionCount | Should -Be 2
            $result.FailedSiteCollectionCount | Should -Be 0
        }
    }

    It 'gives the custom features and their catalog to the collector, and leaves out the web application failure rows' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSWebInventory { @() }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }
            $catalog = @{ 'aaaa' = [PSCustomObject]@{ FeatureId = 'aaaa' } }
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/a' }
                [PSCustomObject]@{ InventoryScope = 'WebApplication'; Url = 'https://intranet'; Title = 'Site collection enumeration failed' }
            )

            $null = Invoke-SPSWebReport -Inventory $inventory -CustomFeatureId @('aaaa') -FullTrustFeatureId @('bbbb') -CustomFeatureCatalog $catalog

            Should -Invoke Get-SPSite -Times 1 -Exactly
            Should -Invoke Get-SPSite -Times 1 -Exactly -ParameterFilter { $Identity -eq 'https://intranet/sites/a' }
            Should -Invoke Get-SPSWebInventory -Times 1 -Exactly -ParameterFilter { $Site.Url -eq 'https://intranet/sites/a' -and $CustomFeatureId -contains 'aaaa' -and $FullTrustFeatureId -contains 'bbbb' -and $CustomFeatureCatalog.ContainsKey('aaaa') }
        }
    }

    It 'gives nothing, and logs nothing, for an inventory without a site collection' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite { throw 'No site collection must be opened.' }
            Mock Get-SPSWebInventory { @() }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }

            $result = Invoke-SPSWebReport -Inventory @([PSCustomObject]@{ InventoryScope = 'WebApplication'; Url = 'https://intranet' })
            $empty = Invoke-SPSWebReport -Inventory @()

            @($result.Webs) | Should -HaveCount 0
            @($empty.Webs) | Should -HaveCount 0
            $empty.SiteCollectionCount | Should -Be 0
            Should -Invoke Add-SPSInventoryEvent -Times 0 -Exactly
        }
    }

    It 'logs one line for each site collection, with its number, its duration, its number of webs and its URL' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSWebInventory {
                if ($Site.Url -match '/big$') { 1..3 | ForEach-Object { [PSCustomObject]@{ WebUrl = ('{0}/{1}' -f $Site.Url, $_); ScanSeconds = 0.1 } } }
                else { [PSCustomObject]@{ WebUrl = $Site.Url; ScanSeconds = 0.1 } }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }

            $null = Invoke-SPSWebReport -Inventory @([PSCustomObject]@{ Url = 'https://intranet/sites/one' }, [PSCustomObject]@{ Url = 'https://intranet/sites/big' })

            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Information' -and $Message -cmatch '^Webs of site collection 1/2 read in \d+(\.\d)? s \(1 web\(s\)\): https://intranet/sites/one$' }
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Information' -and $Message -cmatch '^Webs of site collection 2/2 read in \d+(\.\d)? s \(3 web\(s\)\): https://intranet/sites/big$' }
        }
    }

    It 'does not log a line for each web, which would put thousands of events in the Event Log of a farm with many webs' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSWebInventory { 1..50 | ForEach-Object { [PSCustomObject]@{ WebUrl = ('{0}/{1}' -f $Site.Url, $_); ScanSeconds = 0.1 } } }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }

            $null = Invoke-SPSWebReport -Inventory @([PSCustomObject]@{ Url = 'https://intranet/sites/a' }, [PSCustomObject]@{ Url = 'https://intranet/sites/b' })

            # One line for each of the two site collections, and the summary.
            Should -Invoke Add-SPSInventoryEvent -Times 3 -Exactly
        }
    }

    It 'ends the log with the number of webs, the average time of a web and the three slowest webs' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSWebInventory {
                if ($Site.Url -match '/a$') {
                    [PSCustomObject]@{ WebUrl = 'https://intranet/sites/a'; ScanSeconds = 0.5 }
                    [PSCustomObject]@{ WebUrl = 'https://intranet/sites/a/slow'; ScanSeconds = 12.0 }
                }
                else {
                    [PSCustomObject]@{ WebUrl = 'https://intranet/sites/b'; ScanSeconds = 0.25 }
                    [PSCustomObject]@{ WebUrl = 'https://intranet/sites/b/slow'; ScanSeconds = 3.25 }
                }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }

            $null = Invoke-SPSWebReport -Inventory @([PSCustomObject]@{ Url = 'https://intranet/sites/a' }, [PSCustomObject]@{ Url = 'https://intranet/sites/b' })

            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Information' -and $Message -ceq '4 web(s) read in 2 site collection(s), 4 s on average. The slowest: https://intranet/sites/a/slow (12 s), https://intranet/sites/b/slow (3.25 s), https://intranet/sites/a (0.5 s).' }
        }
    }

    It 'warns, and goes on with the next site collection, when one cannot be opened, and does not count it as read' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                if ($Identity -match '/denied$') { throw 'Access denied' }
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSWebInventory { [PSCustomObject]@{ WebUrl = $Site.Url; ScanSeconds = 0.1 } }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/denied'; SubWebCount = 2 }
                [PSCustomObject]@{ Url = 'https://intranet/sites/b'; SubWebCount = 1 }
            )

            $result = Invoke-SPSWebReport -Inventory $inventory

            @($result.Webs | ForEach-Object { $_.WebUrl }) | Should -Be @('https://intranet/sites/denied', 'https://intranet/sites/b')
            $result.WebCount | Should -Be 1
            $result.SiteCollectionCount | Should -Be 1
            $result.FailedSiteCollectionCount | Should -Be 1
            $failure = @($result.Webs)[0]
            $failure.SiteUrl | Should -Be 'https://intranet/sites/denied'
            $failure.Depth | Should -Be 0
            $failure.WebInventoryComplete | Should -BeFalse
            $failure.WebInventoryWarnings | Should -Be 'The webs of the site collection could not be listed: Access denied'
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match "^The webs of 'https://intranet/sites/denied' could not be read; continuing with the next site collection\. Access denied$" }
            # The log line of the site collection that failed says 0 webs, and no mismatch is reported on top of the failure.
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Information' -and $Message -match '^Webs of site collection 1/2 read in .*\(0 web\(s\)\)' }
            Should -Invoke Add-SPSInventoryEvent -Times 0 -Exactly -ParameterFilter { $Message -match 'SubWebCount' }
        }
    }

    It 'warns, and goes on, when a site collection is not returned by SharePoint' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite { $null }
            Mock Get-SPSWebInventory { throw 'The collector must not run.' }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }

            $result = Invoke-SPSWebReport -Inventory @([PSCustomObject]@{ Url = 'https://intranet/sites/gone' })

            @($result.Webs) | Should -HaveCount 1
            $result.WebCount | Should -Be 0
            @($result.Webs)[0].WebInventoryWarnings | Should -Match "SharePoint did not return a site collection for 'https://intranet/sites/gone'\.$"
            $result.FailedSiteCollectionCount | Should -Be 1
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match "SharePoint did not return a site collection for 'https://intranet/sites/gone'" }
        }
    }

    It 'gives the row of a site collection whose webs cannot be listed, in one line, and does not take it for a web that was read' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSWebInventory {
                if ($Site.Url -match '/locked$') { throw "Access to this Web site has been blocked.`r`n`r`nPlease contact the administrator to resolve this problem." }
                [PSCustomObject]@{ WebUrl = $Site.Url; ScanSeconds = 0.1 }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/a'; SubWebCount = 1 }
                [PSCustomObject]@{ Url = 'https://intranet/sites/locked'; SubWebCount = $null }
                [PSCustomObject]@{ Url = 'https://intranet/sites/b'; SubWebCount = 1 }
            )

            $result = Invoke-SPSWebReport -Inventory $inventory

            @($result.Webs | ForEach-Object { $_.WebUrl }) | Should -Be @('https://intranet/sites/a', 'https://intranet/sites/locked', 'https://intranet/sites/b')
            $result.WebCount | Should -Be 2
            $result.SiteCollectionCount | Should -Be 2
            $result.FailedSiteCollectionCount | Should -Be 1
            @($result.Webs)[1].WebInventoryWarnings | Should -Be 'The webs of the site collection could not be listed: Access to this Web site has been blocked. Please contact the administrator to resolve this problem.'
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match "^The webs of 'https://intranet/sites/locked' could not be read; continuing with the next site collection\. Access to this Web site has been blocked\. Please contact the administrator to resolve this problem\.$" }
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Information' -and $Message -match '^Webs of site collection 2/3 read in .*\(0 web\(s\)\)' }
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Information' -and $Message -ceq '2 web(s) read in 2 site collection(s), 0.1 s on average. The slowest: https://intranet/sites/a (0.1 s), https://intranet/sites/b (0.1 s).' }
            Should -Invoke Add-SPSInventoryEvent -Times 0 -Exactly -ParameterFilter { $Message -match 'SubWebCount' }
        }
    }

    It 'disposes of every site collection that it opens, also when the collector fails, and warns when one cannot be disposed of' {
        InModuleScope SPSSiteInventory.Common {
            $script:Disposed = [System.Collections.Generic.List[string]]::new()
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value {
                    $script:Disposed.Add($this.Url)
                    if ($this.Url -match '/stuck$') { throw 'The site collection cannot be disposed of.' }
                }
                $site
            }
            Mock Get-SPSWebInventory {
                if ($Site.Url -match '/broken$') { throw 'The collector failed.' }
                [PSCustomObject]@{ WebUrl = $Site.Url; ScanSeconds = 0.1 }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }

            $result = Invoke-SPSWebReport -Inventory @([PSCustomObject]@{ Url = 'https://intranet/sites/a' }, [PSCustomObject]@{ Url = 'https://intranet/sites/broken' }, [PSCustomObject]@{ Url = 'https://intranet/sites/stuck' })

            @($script:Disposed) | Should -Be @('https://intranet/sites/a', 'https://intranet/sites/broken', 'https://intranet/sites/stuck')
            $result.FailedSiteCollectionCount | Should -Be 1
            @($result.Webs) | Should -HaveCount 3
            @($result.Webs)[1].SiteUrl | Should -Be 'https://intranet/sites/broken'
            @($result.Webs)[1].WebInventoryComplete | Should -BeFalse
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match "^Could not dispose site collection 'https://intranet/sites/stuck': .*The site collection cannot be disposed of\." }
        }
    }

    It 'warns when the rows of a site collection do not match its SubWebCount, and only then' {
        InModuleScope SPSSiteInventory.Common {
            Mock Get-SPSite {
                $site = [PSCustomObject]@{ Url = $Identity }
                $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
                $site
            }
            Mock Get-SPSWebInventory {
                1..2 | ForEach-Object { [PSCustomObject]@{ WebUrl = ('{0}/{1}' -f $Site.Url, $_); ScanSeconds = 0.1 } }
            }
            Mock Add-SPSInventoryEvent { }
            Mock Write-Progress { }
            Mock Out-Host { }
            $inventory = @(
                [PSCustomObject]@{ Url = 'https://intranet/sites/same'; SubWebCount = 2 }
                [PSCustomObject]@{ Url = 'https://intranet/sites/more'; SubWebCount = 5 }
                [PSCustomObject]@{ Url = 'https://intranet/sites/unknown'; SubWebCount = $null }
                [PSCustomObject]@{ Url = 'https://intranet/sites/nocount' }
            )

            $null = Invoke-SPSWebReport -Inventory $inventory

            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Message -match 'SubWebCount' }
            Should -Invoke Add-SPSInventoryEvent -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -cmatch "^The web report has 2 web\(s\) for site collection 'https://intranet/sites/more', and the inventory counted 5 \(SubWebCount\)\." }
        }
    }
}

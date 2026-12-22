# NotCollectedSignals reaches the report pack, and the HTML report says that signals were not collected. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function New-Site {
        param ([string]$Name, [string]$NotCollected, $FileVersionCount, [hashtable]$Extra = @{})
        $site = [ordered]@{
            InventoryScope = 'SiteCollection'; Url = "https://intranet/sites/$Name"; Title = $Name; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'
            AssessmentStatus = 'Complete'; Category = 1; CategoryName = 'Simple'; Score = 0; Wave = 1; WaveName = 'Quick wins'
            SizeGB = 1; Template = 'STS#0'; Reasons = ''; FileVersionCount = $FileVersionCount; NotCollectedSignals = $NotCollected
        }
        foreach ($key in $Extra.Keys) { $site[$key] = $Extra[$key] }
        [PSCustomObject]$site
    }

    # The line of the risk indicators that lists what no site collection has, and the one that lists what was not collected.
    function Get-QuietLine {
        param ([string]$Html)
        [regex]::Match($Html, '<p class="risk-none">No site collection has: ([^<]+)\.</p>').Groups[1].Value
    }
    function Get-UnknownLine {
        param ([string]$Html)
        [regex]::Match($Html, '<p class="risk-none">Not collected, so not known: ([^<]+)\.</p>').Groups[1].Value
    }
    function Get-RiskRow {
        param ([string]$Html, [string]$Key)
        [regex]::Match($Html, ('<button[^>]*data-ind="{0}".*?</button>' -f $Key)).Value
    }
}

Describe 'Export-SPSInventoryReport and the signals that were not collected' {
    It 'writes the column, and an empty count and not 0 for the signal, in the CSV, the JSON and the datasets that hold a skippable signal' {
        $sites = @((New-Site -Name 'finance' -NotCollected 'FileVersionCount' -FileVersionCount $null), (New-Site -Name 'hr' -NotCollected '' -FileVersionCount 0))

        $output = Export-SPSInventoryReport -InputObject $sites -OutputFolder (Join-Path $TestDrive 'a') -BaseName 'Nc'

        $csv = @(Import-Csv -Path $output.CsvPath)
        $csv[0].NotCollectedSignals | Should -Be 'FileVersionCount'
        $csv[0].FileVersionCount | Should -Be ''
        $csv[1].NotCollectedSignals | Should -Be ''
        $csv[1].FileVersionCount | Should -Be '0'
        foreach ($path in @($output.JsonPath, $output.SitesJsonPath, $output.PermissionsJsonPath, $output.LargeContentJsonPath, $output.CollaborationJsonPath)) {
            $rows = Get-Content -Path $path -Raw | ConvertFrom-Json
            $rows[0].NotCollectedSignals | Should -Be 'FileVersionCount' -Because $path
            $rows[1].NotCollectedSignals | Should -Be '' -Because $path
        }
        $large = Get-Content -Path $output.LargeContentJsonPath -Raw | ConvertFrom-Json
        $large[0].FileVersionCount | Should -BeNullOrEmpty
        $large[1].FileVersionCount | Should -Be 0
    }
}

Describe 'ConvertTo-SPSInventoryHtml and the signals that were not collected' {
    It 'says how many site collections did not collect which signals, and encodes the names' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected 'FileVersionCount; CheckedOutFileCount' -FileVersionCount $null)
            (New-Site -Name 'b' -NotCollected 'FileVersionCount' -FileVersionCount $null)
            (New-Site -Name 'c' -NotCollected '' -FileVersionCount 0)
            (New-Site -Name 'd' -NotCollected 'X<b>' -FileVersionCount 0)
        )

        $html | Should -Match '<strong>3</strong> site collection\(s\) did not collect some signals \(shown as &quot;Not collected&quot; in the detail of the site collection and empty in the CSV and JSON files\): FileVersionCount \(2\), CheckedOutFileCount \(1\), X&lt;b&gt; \(1\)\. A signal that was not collected is not a 0'
    }

    It 'says nothing when every signal was collected, whether the column is empty or missing' {
        $record = New-Site -Name 'a' -NotCollected '' -FileVersionCount 0
        $old = New-Site -Name 'old' -NotCollected '' -FileVersionCount 0
        $old.PSObject.Properties.Remove('NotCollectedSignals')

        $html = ConvertTo-SPSInventoryHtml -InputObject @($record, $old)

        $html | Should -Not -Match 'did not collect some signals'
        $html | Should -Not -Match 'Not collected, so not known'
        $html | Should -Not -Match 'left out of the share'
        Get-QuietLine -Html $html | Should -Match 'high file-version counts'
    }
}

Describe 'The risk indicators and the signals that were not collected' {
    It 'does not say that no site collection has a signal that nobody collected, and says that it is not known' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected 'FileVersionCount' -FileVersionCount $null)
            (New-Site -Name 'b' -NotCollected 'FileVersionCount' -FileVersionCount $null)
            (New-Site -Name 'c' -NotCollected 'FileVersionCount' -FileVersionCount $null)
        )

        Get-QuietLine -Html $html | Should -Not -Match 'high file-version counts'
        Get-QuietLine -Html $html | Should -Match 'checked-out files'
        Get-UnknownLine -Html $html | Should -Be 'high file-version counts (all 3)'
        Get-RiskRow -Html $html -Key 'file-versions' | Should -BeNullOrEmpty
    }

    It 'leaves the site collections that did not collect a signal out of its share, and says so on the row' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected '' -FileVersionCount 5)
            (New-Site -Name 'b' -NotCollected '' -FileVersionCount 0)
            (New-Site -Name 'c' -NotCollected 'FileVersionCount' -FileVersionCount $null)
            (New-Site -Name 'd' -NotCollected 'FileVersionCount' -FileVersionCount $null)
        )

        $row = Get-RiskRow -Html $html -Key 'file-versions'

        $row | Should -Match '<span class="risk-label">Sites with high file-version counts <span class="muted">\(2 not collected, left out of the share\)</span></span>'
        $row | Should -Match '<span class="risk-count"><strong>1</strong> <span class="muted">50%</span></span>'
        $row | Should -Match 'style="width:50%"'
        Get-UnknownLine -Html $html | Should -BeNullOrEmpty
        Get-QuietLine -Html $html | Should -Not -Match 'high file-version counts'
    }

    It 'says how many site collections did not collect a signal that the others do not have' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected '' -FileVersionCount 0)
            (New-Site -Name 'b' -NotCollected 'FileVersionCount' -FileVersionCount $null)
        )

        Get-UnknownLine -Html $html | Should -Be 'high file-version counts (1 of 2; none of the others has it)'
        Get-QuietLine -Html $html | Should -Not -Match 'high file-version counts'
    }

    It 'still counts a site collection that raises an indicator through a signal that was collected' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected 'PublishingWebCount' -FileVersionCount 0 -Extra @{ PublishingInfrastructureEnabled = $true; PublishingWebCount = $null })
            (New-Site -Name 'b' -NotCollected '' -FileVersionCount 0 -Extra @{ PublishingInfrastructureEnabled = $false; PublishingWebCount = 0 })
        )

        $row = Get-RiskRow -Html $html -Key 'publishing-features'

        $row | Should -Match '<span class="risk-count"><strong>1</strong> <span class="muted">50%</span></span>'
        $row | Should -Not -Match 'left out of the share'
        Get-UnknownLine -Html $html | Should -BeNullOrEmpty
    }

    It 'does not count a web application record, as before' {
        $webApp = New-Site -Name 'wa' -NotCollected 'FileVersionCount' -FileVersionCount $null -Extra @{ InventoryScope = 'WebApplication' }
        $html = ConvertTo-SPSInventoryHtml -InputObject @((New-Site -Name 'a' -NotCollected '' -FileVersionCount 0), $webApp)

        Get-UnknownLine -Html $html | Should -BeNullOrEmpty
        Get-QuietLine -Html $html | Should -Match 'high file-version counts'
    }

    It 'knows the indicator that reads each signal that a collector can skip: <Name>' -ForEach @(
        @{ Name = 'FileVersionCount'; Short = 'high file-version counts' }
        @{ Name = 'CheckedOutFileCount'; Short = 'checked-out files' }
        @{ Name = 'HtmlFileCount'; Short = 'HTML files' }
        @{ Name = 'LargeExcelFileCount'; Short = 'large Excel files' }
        @{ Name = 'AudienceTargetedListCount'; Short = 'audience-targeted items' }
        @{ Name = 'AudienceTargetedItemCount'; Short = 'audience-targeted items' }
        @{ Name = 'SiteNotebookCount'; Short = 'a site notebook' }
    ) {
        $marked = & $script:Module { param ($n) (Get-SPSCollectorOption -Settings @{ Exclude = @($n) }).NotCollected } $Name
        $text = @($marked) -join '; '

        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected $text -FileVersionCount $null)
            (New-Site -Name 'b' -NotCollected $text -FileVersionCount $null)
        )

        Get-UnknownLine -Html $html | Should -Match ([regex]::Escape($Short) + ' \(all 2\)')
        Get-QuietLine -Html $html | Should -Not -Match ([regex]::Escape($Short))
    }

    It 'has a case above for every collector that can be skipped, so that a new one is not forgotten' {
        $message = ''
        try { $null = & $script:Module { Get-SPSCollectorOption -Settings @{ Exclude = @('NoSuchCollector') } } }
        catch { $message = $_.Exception.Message }
        $supported = @(($message -replace '^.*can be skipped are: ', '' -replace '\.$', '') -split ', ')

        $supported | Should -HaveCount 7
        $supported | Should -Contain 'FileVersionCount'
        $supported | Should -Contain 'SiteNotebookCount'
    }
}

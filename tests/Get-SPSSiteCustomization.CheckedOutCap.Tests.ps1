# Behavior tests for the cap of the checked-out files scan of Get-SPSSiteCustomization: a library is read up to
# LargeContentThresholds.MaxItemsForCheckedOutFileScanPerLibrary files, and a library that has more leaves the count
# a lower bound. No farm is needed.
BeforeAll {
    $script:RepoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $script:RepoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    # There is no Workflow Manager here: it is taken as not connected, as it is where SharePoint is not installed.
    Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { $null }

    function global:Get-SPAppInstance {
        param($Web)
        @()
    }

    # A page of the query for the checked-out files: its files, and the position of the next page.
    function New-TestPage {
        param ([string[]]$Name, $Position = $null)
        $item = foreach ($fileName in $Name) {
            [PSCustomObject]@{ File = [PSCustomObject]@{ ServerRelativeUrl = "/sites/team/Docs/$fileName" } }
        }
        [PSCustomObject]@{ Items = @($item); Position = $Position }
    }

    # A document library that answers the query for the checked-out files with the pages that it is given, one for each call,
    # and that keeps the queries. The other scans find nothing. Without a query it has no GetItems, and its items are read.
    function New-TestLibrary {
        param (
            [string]$Title = 'Docs',
            [string[]]$CheckedOutFile = @(),
            [object[]]$Page = @(),
            [object[]]$Item = @(),
            [switch]$WithoutQuery,
            [switch]$Failing
        )
        $library = [PSCustomObject]@{
            Title = $Title
            RootFolder = [PSCustomObject]@{ ServerRelativeUrl = "/sites/team/$Title"; Properties = @{} }
            ContentTypes = @()
            WorkflowAssociations = @()
            EventReceivers = @()
            IrmEnabled = $false
            ItemCount = 0
            Views = @()
            CheckedOutFiles = $CheckedOutFile
            EnableVersioning = $false
            Items = $Item
            BaseTemplate = 101
            Fields = @()
            HasExternalDataSource = $false
            Page = $Page
            PageIndex = 0
            Failing = [bool]$Failing
            Queries = [System.Collections.Generic.List[object]]::new()
        }
        if (-not $WithoutQuery) {
            $library | Add-Member -MemberType ScriptMethod -Name GetItems -Value {
                param ($Query)
                if (-not ($Query.PSObject.Properties['Query'] -and [string]$Query.Query -match 'CheckoutUser')) {
                    return [PSCustomObject]@{ Items = @(); ListItemCollectionPosition = $null }
                }
                $this.Queries.Add($Query)
                if ($this.Failing) { throw 'The query exceeds the list view threshold.' }
                $answer = $this.Page[$this.PageIndex]
                $this.PageIndex++
                return [PSCustomObject]@{ Items = @($answer.Items); ListItemCollectionPosition = $answer.Position }
            }
        }
        return $library
    }

    function New-TestSite {
        param ([object[]]$Library)
        $web = [PSCustomObject]@{
            Url = 'https://intranet.contoso.com/sites/team'
            ContentTypes = @(); Lists = $Library; WorkflowAssociations = @(); HasUniqueRoleAssignments = $false
            CustomMasterUrl = ''; Features = @(); Files = @(); IsRootWeb = $true; HasUniqueRoleDefinitions = $true
            RoleDefinitions = @(); Alerts = @(); AlternateCssUrl = ''; RootFolder = [PSCustomObject]@{ WelcomePage = '' }
        }
        $web | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
        [PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team'; Features = @(); Solutions = @(); AllWebs = @($web) }
    }

    function Get-Signal {
        param ($Site, [hashtable]$Threshold = @{})
        $warnings = @()
        $signals = Get-SPSSiteCustomization -Site $Site -LargeContentThresholds $Threshold -WarningVariable warnings -WarningAction SilentlyContinue
        [PSCustomObject]@{ Signals = $signals; Warnings = @($warnings | ForEach-Object { [string]$_ }) }
    }
}

Describe 'Get-SPSSiteCustomization checked-out files cap' {
    It 'counts every checked-out file below the cap and names no lower bound' {
        $library = New-TestLibrary -Page @((New-TestPage -Name 'a.docx', 'b.docx', 'c.docx'))

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 5 }

        $result.Signals.CheckedOutFileCount | Should -Be 3
        $result.Signals.CheckedOutFileExamples | Should -Be 'Docs (3)'
        $result.Signals.LowerBoundSignals | Should -BeExactly ''
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 0
    }

    It 'does not name a lower bound when the library has exactly as many checked-out files as the cap' {
        $library = New-TestLibrary -Page @((New-TestPage -Name 'a.docx', 'b.docx'))

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 2 }

        $result.Signals.CheckedOutFileCount | Should -Be 2
        $result.Signals.LowerBoundSignals | Should -BeExactly ''
        $result.Warnings | Should -HaveCount 0
    }

    It 'stops at the cap, names the count as a lower bound, says it in the example and the warning, and leaves the collection complete' {
        $library = New-TestLibrary -Page @((New-TestPage -Name 'a.docx', 'b.docx', 'c.docx'))

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 2 }

        $result.Signals.CheckedOutFileCount | Should -Be 2
        $result.Signals.CheckedOutFileExamples | Should -Be 'Docs (at least 2)'
        $result.Signals.LowerBoundSignals | Should -BeExactly 'CheckedOutFileCount'
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 1
        $result.Warnings[0] | Should -Match "Checked-out file scan stopped on 'Docs' in web 'https://intranet.contoso.com/sites/team' after 2 file\(s\)"
        $result.Warnings[0] | Should -Match 'LargeContentThresholds\.MaxItemsForCheckedOutFileScanPerLibrary'
        $result.Warnings[0] | Should -Match 'the count is a lower bound'
    }

    It 'reads no page beyond the one that reaches the cap, whatever the size of the library' {
        # 20 pages of 3 files, 60 checked-out files in all: the cap of 7 is reached on the third page.
        $page = @(1..20 | ForEach-Object { New-TestPage -Name "p$($_)a.docx", "p$($_)b.docx", "p$($_)c.docx" -Position 'next' })
        $library = New-TestLibrary -Page $page

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 7 }

        $result.Signals.CheckedOutFileCount | Should -Be 7
        $result.Signals.LowerBoundSignals | Should -BeExactly 'CheckedOutFileCount'
        $library.Queries | Should -HaveCount 3
    }

    It 'names the count as a lower bound when the page that reaches the cap has a next page, without reading it' {
        $library = New-TestLibrary -Page @((New-TestPage -Name 'a.docx', 'b.docx' -Position 'next'), (New-TestPage -Name 'c.docx'))

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 2 }

        $result.Signals.CheckedOutFileCount | Should -Be 2
        $result.Signals.LowerBoundSignals | Should -BeExactly 'CheckedOutFileCount'
        $library.Queries | Should -HaveCount 1
    }

    It 'caps a library at 2000 checked-out files when the setting is not given, in 10 pages of 200' {
        # 2001 checked-out files in 11 pages: the tenth page ends at the cap and has a next page.
        $page = @(foreach ($number in 1..11) {
                $size = if ($number -le 10) { 200 } else { 1 }
                $next = if ($number -le 10) { 'next' } else { $null }
                New-TestPage -Name @(1..$size | ForEach-Object { "p$number-$_.docx" }) -Position $next
            })
        $library = New-TestLibrary -Page $page

        $result = Get-Signal -Site (New-TestSite -Library @($library))

        $result.Signals.CheckedOutFileCount | Should -Be 2000
        $result.Signals.LowerBoundSignals | Should -BeExactly 'CheckedOutFileCount'
        $library.Queries | Should -HaveCount 10
    }

    It 'applies the cap to each library, and says "at least" only for the one that reached it' {
        $big = New-TestLibrary -Title 'Big' -Page @((New-TestPage -Name 'a.docx', 'b.docx', 'c.docx'))
        $small = New-TestLibrary -Title 'Small' -Page @((New-TestPage -Name 'd.docx'))

        $result = Get-Signal -Site (New-TestSite -Library @($big, $small)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 2 }

        $result.Signals.CheckedOutFileCount | Should -Be 3
        $result.Signals.CheckedOutFileExamples | Should -Be 'Big (at least 2); Small (1)'
        $result.Signals.LowerBoundSignals | Should -BeExactly 'CheckedOutFileCount'
    }

    It 'counts a file that the list and the query both give once, so that it does not use the cap twice' {
        $library = New-TestLibrary -CheckedOutFile @('/sites/team/Docs/a.docx', '/sites/team/Docs/b.docx') -Page @((New-TestPage -Name 'a.docx', 'b.docx'))

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 2 }

        $result.Signals.CheckedOutFileCount | Should -Be 2
        $result.Signals.LowerBoundSignals | Should -BeExactly ''
        $result.Warnings | Should -HaveCount 0
    }

    It 'applies the cap to the files that the list gives as checked out, and then neither queries the library nor reads its items' {
        $library = New-TestLibrary -CheckedOutFile @('/sites/team/Docs/a.docx', '/sites/team/Docs/b.docx', '/sites/team/Docs/c.docx') -Page @((New-TestPage -Name 'd.docx'))
        # Reading the items of a huge library is what the cap must avoid: the property says how many times it was read.
        $library | Add-Member -NotePropertyName ItemReads -NotePropertyValue 0
        $library | Add-Member -MemberType ScriptProperty -Name Items -Value { $this.ItemReads++; @() } -Force

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 2 }

        $result.Signals.CheckedOutFileCount | Should -Be 2
        $result.Signals.LowerBoundSignals | Should -BeExactly 'CheckedOutFileCount'
        $library.Queries | Should -HaveCount 0
        $library.ItemReads | Should -Be 0
    }

    It 'does not count a file whose identity cannot be read, and does not use the cap for it' {
        $page = New-TestPage -Name 'a.docx'
        $page.Items = @([PSCustomObject]@{ File = [PSCustomObject]@{} }) + @($page.Items)
        $library = New-TestLibrary -Page @($page)

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 1 }

        $result.Signals.CheckedOutFileCount | Should -Be 1
        $result.Signals.LowerBoundSignals | Should -BeExactly ''
    }

    It 'applies the cap to the items that it reads when the library has no query, and does not count a file that is not checked out' -ForEach @(
        @{ Cap = 3; Count = 3; Bound = '' }
        @{ Cap = 2; Count = 2; Bound = 'CheckedOutFileCount' }
    ) {
        $item = @(
            foreach ($file in @(@('a.docx', 'Online'), @('free.docx', 'None'), @('b.docx', 'Online'), @('c.docx', 'Online'))) {
                [PSCustomObject]@{ File = [PSCustomObject]@{ ServerRelativeUrl = "/sites/team/Docs/$($file[0])"; CheckOutType = $file[1] } }
            }
        )
        $library = New-TestLibrary -WithoutQuery -Item $item

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = $Cap }

        $result.Signals.CheckedOutFileCount | Should -Be $Count
        $result.Signals.LowerBoundSignals | Should -BeExactly $Bound
    }

    It 'is a lower bound and partial when a library reaches the cap and another one cannot be read' {
        $big = New-TestLibrary -Title 'Big' -Page @((New-TestPage -Name 'a.docx', 'b.docx', 'c.docx'))
        $broken = New-TestLibrary -Title 'Broken' -Failing

        $result = Get-Signal -Site (New-TestSite -Library @($big, $broken)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = 2 }

        $result.Signals.LowerBoundSignals | Should -BeExactly 'CheckedOutFileCount'
        $result.Signals.CustomizationInventoryComplete | Should -BeFalse
        ($result.Warnings -join ';') | Should -Match "Checked-out file scan stopped on 'Big'"
        ($result.Warnings -join ';') | Should -Match "Could not read checked-out files on 'Broken'"
    }

    It 'uses the default cap when the setting is not a number above 0' -ForEach @(
        @{ Value = 0 }
        @{ Value = -3 }
        @{ Value = 'many' }
    ) {
        $library = New-TestLibrary -Page @((New-TestPage -Name 'a.docx', 'b.docx', 'c.docx'))

        $result = Get-Signal -Site (New-TestSite -Library @($library)) -Threshold @{ MaxItemsForCheckedOutFileScanPerLibrary = $Value }

        $result.Signals.CheckedOutFileCount | Should -Be 3
        $result.Signals.LowerBoundSignals | Should -BeExactly ''
    }
}

Describe 'The cap of the checked-out files scan in the settings and the documentation' {
    It 'is in both example configurations, with 2000, and in the Configuration wiki page' {
        foreach ($file in @('inventory-settings.example.psd1', 'inventory-settings.onprem.example.psd1')) {
            $settings = Get-SPSInventorySetting -Path (Join-Path $script:RepoRoot "src/config/$file")
            $settings.LargeContentThresholds.MaxItemsForCheckedOutFileScanPerLibrary | Should -Be 2000 -Because $file
        }
        $wiki = Get-Content -Path (Join-Path $script:RepoRoot 'wiki/Configuration.md') -Raw
        $wiki | Should -Match '(?m)^    MaxItemsForCheckedOutFileScanPerLibrary = 2000'
        $wiki | Should -Match '(?m)^- `MaxItemsForCheckedOutFileScanPerLibrary` '
    }
}

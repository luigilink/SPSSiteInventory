# A collector that the operator skipped (Collectors.Exclude) does not run, and its signal is not collected: it is empty and named,
# and it is not a 0. Without the list nothing changes. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function global:Get-SPAppInstance {
        param($Web)
        @()
    }

    # These tests are about the collectors that the operator skips: a Workflow Manager that is connected and has nothing is not their subject.
    Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { 0 }
    Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common { 0 }

    # A document library that answers each scan with one file and records the queries it receives.
    function New-TestLibrary {
        $library = [PSCustomObject]@{
            Title = 'Docs'
            RootFolder = [PSCustomObject]@{ ServerRelativeUrl = '/sites/team/Docs'; Properties = @{} }
            ContentTypes = @(); WorkflowAssociations = @(); EventReceivers = @(); IrmEnabled = $false; ItemCount = 0; Views = @()
            CheckedOutFiles = @(); EnableVersioning = $false; Items = @(); BaseTemplate = 101; Fields = @(); HasExternalDataSource = $false
            Log = [System.Collections.Generic.List[string]]::new()
        }
        $library | Add-Member -MemberType ScriptMethod -Name GetItems -Value {
            param ($Query)
            $text = if ($Query.PSObject.Properties['Query']) { [string]$Query.Query } else { '' }
            $kind = if ($text -match 'CheckoutUser') { 'CheckedOut' } elseif ($text -match '>xlsx<') { 'Excel' } elseif ($text -match '>htm<') { 'Html' } elseif ($text) { 'Other' } else { 'Versions' }
            $this.Log.Add($kind)
            $file = [PSCustomObject]@{ ServerRelativeUrl = "/sites/team/Docs/$kind.xlsx"; Versions = @(1..60); Length = [long](12MB) }
            return [PSCustomObject]@{ Items = @([PSCustomObject]@{ File = $file }); ListItemCollectionPosition = $null }
        }
        return $library
    }

    function New-TestSite {
        param ([object]$Library)
        $web = [PSCustomObject]@{
            Url = 'https://intranet.contoso.com/sites/team'
            ContentTypes = @(); Lists = @($Library); WorkflowAssociations = @(); HasUniqueRoleAssignments = $false
            CustomMasterUrl = ''; Features = @(); Files = @(); IsRootWeb = $true; HasUniqueRoleDefinitions = $true
            RoleDefinitions = @(); Alerts = @(); AlternateCssUrl = ''; RootFolder = [PSCustomObject]@{ WelcomePage = '' }
        }
        $web | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
        [PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team'; Features = @(); Solutions = @(); AllWebs = @($web) }
    }

    function Get-Signal {
        param ($Library, [string[]]$Exclude = @())
        $warnings = @()
        $signals = Get-SPSSiteCustomization -Site (New-TestSite -Library $Library) -ExcludedCollector $Exclude -ScanHtmlFile -WarningVariable warnings -WarningAction SilentlyContinue
        [PSCustomObject]@{ Signals = $signals; Warnings = @($warnings | ForEach-Object { [string]$_ }) }
    }
}

Describe 'Get-SPSSiteCustomization and the collectors that are skipped' {
    It 'collects every signal without the list, and names none as not collected' {
        $library = New-TestLibrary

        $result = Get-Signal -Library $library

        $result.Signals.NotCollectedSignals | Should -BeExactly ''
        $result.Signals.FileVersionCount | Should -Be 1
        $result.Signals.CheckedOutFileCount | Should -Be 1
        $result.Signals.LargeExcelFileCount | Should -Be 1
        $result.Signals.HtmlFileCount | Should -Be 1
        @($library.Log) | Should -Contain 'Versions'
        @($library.Log) | Should -Contain 'CheckedOut'
        @($library.Log) | Should -Contain 'Excel'
        @($library.Log) | Should -Contain 'Html'
    }

    It 'does not run the skipped collectors, leaves their signals empty and named, and keeps the others' {
        $library = New-TestLibrary

        $result = Get-Signal -Library $library -Exclude @('CheckedOutFileCount', 'FileVersionCount', 'LargeExcelFileCount')

        @($library.Log) | Should -Not -Contain 'Versions'
        @($library.Log) | Should -Not -Contain 'CheckedOut'
        @($library.Log) | Should -Not -Contain 'Excel'
        @($library.Log) | Should -Contain 'Html'
        $result.Signals.NotCollectedSignals | Should -BeExactly 'FileVersionCount; CheckedOutFileCount; LargeExcelFileCount'
        foreach ($name in 'FileVersionCount', 'FileVersionExamples', 'CheckedOutFileCount', 'CheckedOutFileExamples', 'LargeExcelFileCount', 'LargeExcelFileExamples') {
            $result.Signals.ContainsKey($name) | Should -BeTrue -Because $name
            $result.Signals[$name] | Should -BeNullOrEmpty -Because $name
        }
        $result.Signals.HtmlFileCount | Should -Be 1
        $result.Signals.LowerBoundSignals | Should -BeExactly ''
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 0
    }

    It 'skips both audience counts with either name, and the HTML files and the site notebooks too' {
        $result = Get-Signal -Library (New-TestLibrary) -Exclude @('SiteNotebookCount', 'AudienceTargetedItemCount', 'HtmlFileCount')

        $result.Signals.NotCollectedSignals | Should -BeExactly 'HtmlFileCount; AudienceTargetedListCount; AudienceTargetedItemCount; SiteNotebookCount'
        $result.Signals.AudienceTargetedListCount | Should -BeNullOrEmpty
        $result.Signals.AudienceTargetedExamples | Should -BeNullOrEmpty
    }

    It 'rejects a signal that cannot be skipped before it reads the site collection: <Name>' -ForEach @(
        @{ Name = 'Workflow2010Count' }
        @{ Name = 'InfoPathFormCount' }
        @{ Name = 'NoSuchSignal' }
    ) {
        $library = New-TestLibrary

        { Get-Signal -Library $library -Exclude @($Name) } | Should -Throw -ExpectedMessage "*Collectors.Exclude*"
        @($library.Log) | Should -HaveCount 0
    }
}

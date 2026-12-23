# A Workflow Manager that is not connected, or that cannot be read, gives no count: the SharePoint 2013 workflow signals are not collected,
# which is not the same as 0, so that a 0 always means that none was found. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function global:Get-SPAppInstance {
        param($Web)
        @()
    }

    function New-TestWeb {
        param ([string]$Url)
        $web = [PSCustomObject]@{
            Url = $Url
            ContentTypes = @(); Lists = @(); WorkflowAssociations = @(); HasUniqueRoleAssignments = $false
            CustomMasterUrl = ''; Features = @(); Files = @(); IsRootWeb = $false; HasUniqueRoleDefinitions = $true
            RoleDefinitions = @(); Alerts = @(); AlternateCssUrl = ''; RootFolder = [PSCustomObject]@{ WelcomePage = '' }
        }
        $web | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
        $web
    }

    # A site collection of three webs: /one, /two and /three.
    function New-TestSite {
        param ([string[]]$Name = @('one', 'two', 'three'))
        [PSCustomObject]@{
            Url = 'https://intranet.contoso.com/sites/team'; Features = @(); Solutions = @()
            AllWebs = @($Name | ForEach-Object { New-TestWeb -Url ('https://intranet.contoso.com/sites/team/{0}' -f $_) })
        }
    }

    function Get-Signal {
        param ([object]$Site, [string[]]$Exclude = @())
        $warnings = @()
        $signals = Get-SPSSiteCustomization -Site $Site -ExcludedCollector $Exclude -WarningVariable warnings -WarningAction SilentlyContinue
        [PSCustomObject]@{ Signals = $signals; Warnings = @($warnings | ForEach-Object { [string]$_ }) }
    }
}

Describe 'Get-SPSSiteCustomization and the SharePoint 2013 workflow signals' {
    It 'adds up the subscriptions and the running instances of every web, and names nothing as not collected' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common {
            switch -Regex ($Web.Url) { '/one$' { 2 } '/two$' { 3 } default { 0 } }
        }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common {
            switch -Regex ($Web.Url) { '/one$' { 1 } '/three$' { 4 } default { 0 } }
        }

        $result = Get-Signal -Site (New-TestSite)

        $result.Signals.Workflow2013Count | Should -Be 5
        $result.Signals.Workflow2013RunningInstanceCount | Should -Be 5
        $result.Signals.NotCollectedSignals | Should -BeExactly ''
        $result.Signals.WorkflowManagerNotConnected | Should -BeFalse
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 0
        Should -Invoke Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common -Times 3 -Exactly
    }

    It 'keeps a 0 when Workflow Manager is connected and nothing is deployed: none was found' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { 0 }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common { 0 }

        $result = Get-Signal -Site (New-TestSite)

        $result.Signals.Workflow2013Count | Should -Be 0
        $result.Signals.Workflow2013RunningInstanceCount | Should -Be 0
        $result.Signals.NotCollectedSignals | Should -BeExactly ''
    }

    It 'does not collect the signals when Workflow Manager is not connected, does not ask the other webs, and stays complete without a warning' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { $null }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common { $null }

        $result = Get-Signal -Site (New-TestSite)

        $result.Signals.ContainsKey('Workflow2013Count') | Should -BeTrue
        $result.Signals.Workflow2013Count | Should -BeNullOrEmpty
        $result.Signals.Workflow2013RunningInstanceCount | Should -BeNullOrEmpty
        $result.Signals.NotCollectedSignals | Should -BeExactly 'Workflow2013Count; Workflow2013RunningInstanceCount'
        $result.Signals.WorkflowManagerNotConnected | Should -BeTrue
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 0
        Should -Invoke Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common -Times 1 -Exactly
        Should -Invoke Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common -Times 0 -Exactly
    }

    It 'does not collect the signals when a read fails, makes the site collection partial and warns once, whatever the number of webs' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { throw 'The Workflow Manager endpoint is not reachable' }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common { 0 }

        $result = Get-Signal -Site (New-TestSite)

        $result.Signals.Workflow2013Count | Should -BeNullOrEmpty
        $result.Signals.Workflow2013RunningInstanceCount | Should -BeNullOrEmpty
        $result.Signals.NotCollectedSignals | Should -BeExactly 'Workflow2013Count; Workflow2013RunningInstanceCount'
        $result.Signals.WorkflowManagerNotConnected | Should -BeFalse -Because 'the read failed: it is not that Workflow Manager is not connected'
        $result.Signals.CustomizationInventoryComplete | Should -BeFalse
        $result.Warnings | Should -HaveCount 1
        $result.Warnings[0] | Should -Match "Workflow Manager subscriptions or running instances could not be read on web 'https://intranet\.contoso\.com/sites/team/one'"
        $result.Warnings[0] | Should -Match 'The Workflow Manager endpoint is not reachable'
        $result.Warnings[0] | Should -Match "Workflow2013Count and Workflow2013RunningInstanceCount are not collected for site collection 'https://intranet\.contoso\.com/sites/team': The Workflow Manager endpoint is not reachable"
        Should -Invoke Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common -Times 1 -Exactly
    }

    It 'does not keep the count of the webs that were read when a later web cannot be read: it would be a lower bound given as a count' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common {
            if ($Web.Url -match '/two$') { throw 'Access denied' }
            4
        }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common { 1 }

        $result = Get-Signal -Site (New-TestSite)

        $result.Signals.Workflow2013Count | Should -BeNullOrEmpty
        $result.Signals.Workflow2013RunningInstanceCount | Should -BeNullOrEmpty
        $result.Signals.NotCollectedSignals | Should -BeExactly 'Workflow2013Count; Workflow2013RunningInstanceCount'
        $result.Signals.CustomizationInventoryComplete | Should -BeFalse
        Should -Invoke Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common -Times 2 -Exactly
    }

    It 'does not collect only the running instances when their API is not available, and keeps the subscriptions' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { 3 }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common { $null }

        $result = Get-Signal -Site (New-TestSite -Name @('one', 'two'))

        $result.Signals.Workflow2013Count | Should -Be 6
        $result.Signals.Workflow2013RunningInstanceCount | Should -BeNullOrEmpty
        $result.Signals.NotCollectedSignals | Should -BeExactly 'Workflow2013RunningInstanceCount'
        $result.Signals.WorkflowManagerNotConnected | Should -BeFalse -Because 'Workflow Manager is connected: only its instance API is not available'
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 0
    }

    It 'does not collect the running instances of the site collection when one of its webs has no instance API' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { 1 }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common {
            if ($Web.Url -match '/two$') { return $null }
            2
        }

        $result = Get-Signal -Site (New-TestSite)

        $result.Signals.Workflow2013Count | Should -Be 3
        $result.Signals.Workflow2013RunningInstanceCount | Should -BeNullOrEmpty
        $result.Signals.NotCollectedSignals | Should -BeExactly 'Workflow2013RunningInstanceCount'
    }

    It 'names the collectors that the operator skipped before the signals that could not be read, without a repeat' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { $null }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common { $null }

        $result = Get-Signal -Site (New-TestSite -Name @('one')) -Exclude @('FileVersionCount', 'CheckedOutFileCount')

        $result.Signals.NotCollectedSignals | Should -BeExactly 'FileVersionCount; CheckedOutFileCount; Workflow2013Count; Workflow2013RunningInstanceCount'
    }

    It 'reads the webs of every site collection on its own: a site collection that could be read is not marked because of another' {
        Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common {
            if ($Web.Url -match '/down/') { return $null }
            1
        }
        Mock Get-SPSWorkflowRunningInstanceCount -ModuleName SPSSiteInventory.Common { 0 }
        $down = [PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/down'; Features = @(); Solutions = @(); AllWebs = @((New-TestWeb -Url 'https://intranet.contoso.com/sites/down/root')) }

        $first = Get-Signal -Site $down
        $second = Get-Signal -Site (New-TestSite -Name @('one'))

        $first.Signals.NotCollectedSignals | Should -BeExactly 'Workflow2013Count; Workflow2013RunningInstanceCount'
        $second.Signals.NotCollectedSignals | Should -BeExactly ''
        $second.Signals.Workflow2013Count | Should -Be 1
    }
}

# Behavior tests for the event receiver detail of Get-SPSSiteCustomization: which assemblies and classes the EventReceivers
# signal counts, and the solution that ships each assembly. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    # There is no Workflow Manager here: it is taken as not connected, as it is where SharePoint is not installed.
    Mock Get-SPSWorkflowSubscriptionCount -ModuleName SPSSiteInventory.Common { $null }
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function global:Get-SPAppInstance {
        param($Web)
        @()
    }

    $script:Contoso = 'Contoso.Intranet, Version=1.0.0.0, Culture=neutral, PublicKeyToken=0123456789abcdef'
    $script:Fabrikam = 'Fabrikam.Docs, Version=2.0.0.0, Culture=neutral, PublicKeyToken=null'
    $script:Native = 'Microsoft.SharePoint, Version=16.0.0.0, Culture=neutral, PublicKeyToken=71e9bce111e9429c'

    function New-TestReceiver {
        param ([string]$Assembly = $script:Contoso, [string]$Class = 'Contoso.Intranet.ItemReceiver', [string]$Type = 'ItemAdded')
        [PSCustomObject]@{ Assembly = $Assembly; Class = $Class; Type = $Type }
    }

    function New-TestList {
        param ([string]$Title = 'Tasks', [string]$Url = '/sites/team/Lists/Tasks', [object[]]$Receiver = @())
        [PSCustomObject]@{
            ID = [guid]::NewGuid()
            Title = $Title
            RootFolder = [PSCustomObject]@{ ServerRelativeUrl = $Url; Properties = @{} }
            ContentTypes = @()
            WorkflowAssociations = @()
            EventReceivers = $Receiver
            IrmEnabled = $false
            ItemCount = 0
            Views = @()
            CheckedOutFiles = @()
            EnableVersioning = $false
            Items = @()
            BaseTemplate = 100
            Fields = @()
            HasExternalDataSource = $false
        }
    }

    function New-TestWeb {
        param ([string]$Url = 'https://intranet.contoso.com/sites/team', [object[]]$List = @(), [bool]$IsRootWeb = $true)
        $web = [PSCustomObject]@{
            Url = $Url
            ContentTypes = @(); Lists = $List; WorkflowAssociations = @(); HasUniqueRoleAssignments = $false
            CustomMasterUrl = ''; Features = @(); Files = @(); IsRootWeb = $IsRootWeb; HasUniqueRoleDefinitions = $true
            RoleDefinitions = @(); Alerts = @(); AlternateCssUrl = ''; RootFolder = [PSCustomObject]@{ WelcomePage = '' }
        }
        $web | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
        $web
    }

    function New-TestSite {
        param ([object[]]$Web)
        [PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team'; Features = @(); Solutions = @(); AllWebs = @($Web) }
    }

    function Get-Signal {
        param ($Site, $Index = $null, [string[]]$Ignore = @())
        $warnings = @()
        $parameters = @{ Site = $Site }
        if ($null -ne $Index) { $parameters['SolutionAssemblyIndex'] = $Index }
        if ($Ignore.Count -gt 0) { $parameters['IgnoredEventReceiverAssembly'] = $Ignore }
        $signals = Get-SPSSiteCustomization @parameters -WarningVariable warnings -WarningAction SilentlyContinue
        [PSCustomObject]@{ Signals = $signals; Warnings = @($warnings | ForEach-Object { [string]$_ }) }
    }

    function New-Index {
        param ([object[]]$Package)
        & $script:Module { param ($Value) Get-SPSSolutionAssemblyIndex -SolutionPackages $Value } $Package
    }
}

Describe 'Get-SPSSiteCustomization event receivers' {
    It 'counts the custom receivers as before, and leaves out the Microsoft ones' {
        $list = New-TestList -Receiver @(
            (New-TestReceiver)
            (New-TestReceiver -Type 'ItemUpdated')
            (New-TestReceiver -Assembly $script:Native -Class 'Microsoft.SharePoint.Native' -Type 'ItemDeleting')
            (New-TestReceiver -Assembly $script:Fabrikam -Class 'Fabrikam.Docs.Receiver')
        )

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        $result.Signals.EventReceivers | Should -Be 3
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 0
    }

    It 'groups the custom receivers by assembly and class over all the lists and the webs of the site collection' {
        $first = New-TestList -Title 'First' -Url '/sites/team/Lists/First' -Receiver @((New-TestReceiver -Type 'ItemAdded'), (New-TestReceiver -Type 'ItemUpdated'))
        $second = New-TestList -Title 'Second' -Url '/sites/team/hr/Lists/Second' -Receiver @((New-TestReceiver -Type 'ItemAdded'), (New-TestReceiver -Assembly $script:Fabrikam -Class 'Fabrikam.Docs.Receiver'))
        $site = New-TestSite -Web @((New-TestWeb -List @($first)), (New-TestWeb -Url 'https://intranet.contoso.com/sites/team/hr' -List @($second) -IsRootWeb $false))

        $result = Get-Signal -Site $site

        $row = @($result.Signals.EventReceiverClasses)
        $row | Should -HaveCount 2
        $contoso = @($row | Where-Object { $_.AssemblyName -eq 'Contoso.Intranet' })[0]
        $contoso.SiteUrl | Should -Be 'https://intranet.contoso.com/sites/team'
        $contoso.Class | Should -Be 'Contoso.Intranet.ItemReceiver'
        $contoso.ReceiverCount | Should -Be 3
        $contoso.ListCount | Should -Be 2
        $contoso.EventTypes | Should -Be 'ItemAdded; ItemUpdated'
        $contoso.FirstListUrl | Should -Be '/sites/team/Lists/First'
        $result.Signals.EventReceivers | Should -Be 4
    }

    It 'splits the assembly into its name, version and public key token' {
        $list = New-TestList -Receiver @((New-TestReceiver), (New-TestReceiver -Assembly $script:Fabrikam -Class 'Fabrikam.Docs.Receiver'))

        $row = @((Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))).Signals.EventReceiverClasses)

        $contoso = @($row | Where-Object { $_.AssemblyName -eq 'Contoso.Intranet' })[0]
        $contoso.Assembly | Should -Be $script:Contoso
        $contoso.AssemblyVersion | Should -Be '1.0.0.0'
        $contoso.PublicKeyToken | Should -Be '0123456789abcdef'
        $fabrikam = @($row | Where-Object { $_.AssemblyName -eq 'Fabrikam.Docs' })[0]
        $fabrikam.PublicKeyToken | Should -Be ''
    }

    It 'writes the examples: the largest rows first, with the counts and where the first receiver is' {
        $list = New-TestList -Url '/sites/team/Lists/Tasks' -Receiver @(
            (New-TestReceiver -Class 'Contoso.Intranet.Small')
            (New-TestReceiver -Class 'Contoso.Intranet.Big' -Type 'ItemAdded')
            (New-TestReceiver -Class 'Contoso.Intranet.Big' -Type 'ItemUpdated')
        )

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        $result.Signals.EventReceiverExamples | Should -Be 'Contoso.Intranet / Contoso.Intranet.Big: 2 receiver(s) on 1 list(s), first /sites/team/Lists/Tasks; Contoso.Intranet / Contoso.Intranet.Small: 1 receiver(s) on 1 list(s), first /sites/team/Lists/Tasks'
    }

    It 'gives five examples at most, and a row for each class' {
        $receiver = 1..7 | ForEach-Object { New-TestReceiver -Class ('Contoso.Intranet.C{0}' -f $_) }
        $list = New-TestList -Receiver $receiver

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        @($result.Signals.EventReceiverClasses) | Should -HaveCount 7
        @($result.Signals.EventReceiverExamples -split '; ') | Should -HaveCount 5
    }

    It 'gives no row and no example when the receivers are Microsoft ones, or there is none' -ForEach @(
        @{ Case = 'no receiver'; Kind = 'none' }
        @{ Case = 'Microsoft receivers'; Kind = 'microsoft' }
        @{ Case = 'a receiver with no assembly'; Kind = 'unknown' }
    ) {
        $receiver = switch ($Kind) {
            'none' { @() }
            'microsoft' { @((New-TestReceiver -Assembly $script:Native -Class 'Microsoft.SharePoint.Native')) }
            'unknown' { @((New-TestReceiver -Assembly '' -Class 'Remote')) }
        }
        $list = New-TestList -Receiver $receiver

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        $result.Signals.EventReceivers | Should -Be 0 -Because $Case
        @($result.Signals.EventReceiverClasses) | Should -HaveCount 0
        $result.Signals.EventReceiverExamples | Should -Be ''
    }

    It 'says NotChecked, and names no solution, when no package was inspected' {
        $list = New-TestList -Receiver @((New-TestReceiver))

        $row = @((Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))).Signals.EventReceiverClasses)

        $row[0].SolutionMatch | Should -BeExactly 'NotChecked'
        $row[0].FarmSolutionName | Should -Be ''
    }

    It 'names the farm solution that ships the assembly when the packages were inspected, in the rows and in the examples' {
        $index = New-Index @(
            [PSCustomObject]@{ PackageName = 'Contoso.Intranet.wsp'; FarmSolutionName = 'contoso.intranet.wsp'; Assemblies = @([PSCustomObject]@{ Name = 'Contoso.Intranet'; PublicKeyToken = '0123456789abcdef'; Version = '1.0.0.0'; IsSatellite = $false; IsManaged = $true }) }
        )
        $list = New-TestList -Receiver @((New-TestReceiver), (New-TestReceiver -Assembly $script:Fabrikam -Class 'Fabrikam.Docs.Receiver'))

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list)))) -Index $index

        $row = @($result.Signals.EventReceiverClasses)
        $contoso = @($row | Where-Object { $_.AssemblyName -eq 'Contoso.Intranet' })[0]
        $contoso.SolutionMatch | Should -BeExactly 'AssemblyNameAndKey'
        $contoso.FarmSolutionName | Should -Be 'contoso.intranet.wsp'
        $contoso.PackageName | Should -Be 'Contoso.Intranet.wsp'
        $fabrikam = @($row | Where-Object { $_.AssemblyName -eq 'Fabrikam.Docs' })[0]
        $fabrikam.SolutionMatch | Should -BeExactly 'None'
        $result.Signals.EventReceiverExamples | Should -Match 'Contoso\.Intranet / Contoso\.Intranet\.ItemReceiver: 1 receiver\(s\) on 1 list\(s\), first /sites/team/Lists/Tasks \(solution contoso\.intranet\.wsp\)'
        $result.Signals.EventReceiverExamples | Should -Match 'Fabrikam\.Docs / Fabrikam\.Docs\.Receiver: 1 receiver\(s\) on 1 list\(s\), first /sites/team/Lists/Tasks$'
    }

    It 'keeps the count exact, leaves the site complete and warns once when it has more than 200 assemblies and classes' {
        $receiver = 1..205 | ForEach-Object { New-TestReceiver -Class ('Contoso.Intranet.C{0:000}' -f $_) }
        $list = New-TestList -Receiver $receiver

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        $result.Signals.EventReceivers | Should -Be 205
        @($result.Signals.EventReceiverClasses) | Should -HaveCount 200
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 1
        $result.Warnings[0] | Should -Match "Event receiver rows stopped after 200 assemblies and classes on site 'https://intranet\.contoso\.com/sites/team'; EventReceivers stays exact\."
    }

    It 'keeps counting the classes that have a row after the limit, and does not warn at the limit' {
        $receiver = @(1..200 | ForEach-Object { New-TestReceiver -Class ('Contoso.Intranet.C{0:000}' -f $_) }) + @(New-TestReceiver -Class 'Contoso.Intranet.C001')
        $list = New-TestList -Receiver $receiver

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        @($result.Signals.EventReceiverClasses) | Should -HaveCount 200
        @($result.Signals.EventReceiverClasses | Where-Object { $_.Class -eq 'Contoso.Intranet.C001' })[0].ReceiverCount | Should -Be 2
        $result.Warnings | Should -HaveCount 0
    }

    It 'keeps the signal and the other counts when the detail cannot be built, and warns with the reason' -ForEach @(
        @{ Detail = 'ConvertTo-SPSEventReceiverClassRow' }
        @{ Detail = 'Get-SPSEventReceiverExample' }
    ) {
        Mock -ModuleName SPSSiteInventory.Common -CommandName $Detail -MockWith { throw 'The detail failed.' }
        $list = New-TestList -Receiver @((New-TestReceiver), (New-TestReceiver -Type 'ItemUpdated'))

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        $result.Signals.EventReceivers | Should -Be 2
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        @($result.Signals.EventReceiverClasses) | Should -HaveCount 0
        $result.Signals.EventReceiverExamples | Should -BeExactly ''
        $result.Warnings | Should -HaveCount 1
        $result.Warnings[0] | Should -Match "The event receivers of site 'https://intranet\.contoso\.com/sites/team' could not be listed by assembly and class: The detail failed\.; EventReceivers stays exact\."
    }

    It 'keeps counting the receivers and the lists, and gives no detail, when the first receiver cannot be grouped, and warns once with the reason' {
        Mock -ModuleName SPSSiteInventory.Common -CommandName Add-SPSEventReceiverClass -MockWith { throw 'The grouping failed.' }
        $first = New-TestList -Title 'First' -Url '/sites/team/Lists/First' -Receiver @((New-TestReceiver), (New-TestReceiver -Type 'ItemUpdated'))
        $second = New-TestList -Title 'Second' -Url '/sites/team/Lists/Second' -Receiver @((New-TestReceiver -Class 'Contoso.Intranet.Other'))

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($first, $second))))

        $result.Signals.EventReceivers | Should -Be 3
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Signals.ContentTypeInventoryComplete | Should -BeTrue
        @($result.Signals.EventReceiverClasses) | Should -HaveCount 0
        $result.Signals.EventReceiverExamples | Should -BeExactly ''
        $result.Warnings | Should -HaveCount 1
        $result.Warnings[0] | Should -BeExactly "The event receivers of site 'https://intranet.contoso.com/sites/team' could not be listed by assembly and class: The grouping failed.; EventReceivers stays exact."
        Should -Invoke Add-SPSEventReceiverClass -ModuleName SPSSiteInventory.Common -Times 1 -Exactly
    }

    It 'discards the detail of the site, and goes on counting, when a receiver in the middle cannot be grouped' {
        # The groups that were made before the failure stay in the table: dropping the detail has to drop them too.
        Mock -ModuleName SPSSiteInventory.Common -CommandName Add-SPSEventReceiverClass -MockWith {
            $group = [PSCustomObject]@{
                Assembly = [string]$Receiver.Assembly; Class = [string]$Receiver.Class; ReceiverCount = 1
                List = [System.Collections.Generic.HashSet[string]]::new(); EventType = [System.Collections.Generic.HashSet[string]]::new(); FirstListUrl = '/sites/team/Lists/First'
            }
            $Table.Add(('{0}|{1}' -f $Receiver.Assembly, $Receiver.Class), $group)
            $true
        }
        Mock -ModuleName SPSSiteInventory.Common -CommandName Add-SPSEventReceiverClass -ParameterFilter { $Receiver.Class -eq 'Contoso.Intranet.Bad' } -MockWith { throw 'The grouping failed.' }
        $first = New-TestList -Title 'First' -Url '/sites/team/Lists/First' -Receiver @((New-TestReceiver), (New-TestReceiver -Class 'Contoso.Intranet.Bad'), (New-TestReceiver -Class 'Contoso.Intranet.After'))
        $second = New-TestList -Title 'Second' -Url '/sites/team/Lists/Second' -Receiver @((New-TestReceiver -Class 'Contoso.Intranet.Later'))

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($first, $second))))

        $result.Signals.EventReceivers | Should -Be 4
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        @($result.Signals.EventReceiverClasses) | Should -HaveCount 0
        $result.Signals.EventReceiverExamples | Should -BeExactly ''
        $result.Warnings | Should -HaveCount 1
        $result.Warnings[0] | Should -Match 'could not be listed by assembly and class: The grouping failed\.; EventReceivers stays exact\.$'
        Should -Invoke Add-SPSEventReceiverClass -ModuleName SPSSiteInventory.Common -Times 2 -Exactly
    }

    It 'does not warn that rows were left out when the detail failed, only that it failed' {
        Mock -ModuleName SPSSiteInventory.Common -CommandName Add-SPSEventReceiverClass -MockWith { $false }
        Mock -ModuleName SPSSiteInventory.Common -CommandName ConvertTo-SPSEventReceiverClassRow -MockWith { throw 'The rows failed.' }
        $list = New-TestList -Receiver @((New-TestReceiver))

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        $result.Warnings | Should -HaveCount 1
        $result.Warnings[0] | Should -Match 'could not be listed by assembly and class: The rows failed\.'
        $result.Warnings[0] | Should -Not -Match 'stopped after'
    }

    It 'gives the rows of a site collection its own URL' {
        $list = New-TestList -Receiver @((New-TestReceiver))

        $row = @((Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))).Signals.EventReceiverClasses)

        $row[0].SiteUrl | Should -Be 'https://intranet.contoso.com/sites/team'
    }
}

Describe 'Get-SPSSiteCustomization and the event receivers that the settings ignore' {
    BeforeAll {
        $script:Agent = 'TrendMicro.PortalProtect.hookWCUtility, Version=2.5.0.0, Culture=neutral, PublicKeyToken=3d25d8fff8a3665b'
        $script:AgentClass = 'TrendMicro.PortalProtect.hookWCUtility.PPItemEventReceiver'
        # One list with the receivers of an antivirus (two events) and one of the site's own code.
        $script:NewListWithAgent = {
            New-TestList -Receiver @(
                (New-TestReceiver -Assembly $script:Agent -Class $script:AgentClass -Type 'ItemAdding')
                (New-TestReceiver -Assembly $script:Agent -Class $script:AgentClass -Type 'ItemUpdating')
                (New-TestReceiver)
            )
        }
    }

    It 'counts every custom receiver, and ignores none, when no assembly is named: the signal of the earlier versions' {
        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListWithAgent)))))

        $result.Signals.EventReceivers | Should -Be 3
        $result.Signals.IgnoredEventReceivers | Should -Be 0
        @($result.Signals.EventReceiverClasses | Where-Object { $_.Ignored }) | Should -HaveCount 0
    }

    It 'does not count the receivers of an ignored assembly, counts them apart, and counts the others as before' {
        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListWithAgent))))) -Ignore @('TrendMicro.PortalProtect.*')

        $result.Signals.EventReceivers | Should -Be 1
        $result.Signals.IgnoredEventReceivers | Should -Be 2
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
        $result.Warnings | Should -HaveCount 0
    }

    It 'keeps the ignored receivers in the rows, marked Ignored, with their counts' {
        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListWithAgent))))) -Ignore @('TrendMicro.PortalProtect.*')

        $row = @($result.Signals.EventReceiverClasses)
        $row | Should -HaveCount 2
        $agent = @($row | Where-Object { $_.Class -eq $script:AgentClass })[0]
        $agent.Ignored | Should -BeTrue
        $agent.ReceiverCount | Should -Be 2
        $agent.EventTypes | Should -Be 'ItemAdding; ItemUpdating'
        $agent.AssemblyName | Should -Be 'TrendMicro.PortalProtect.hookWCUtility'
        @($row | Where-Object { $_.Class -eq 'Contoso.Intranet.ItemReceiver' })[0].Ignored | Should -BeFalse
    }

    It 'leaves the ignored receivers out of the examples, which describe the count' {
        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListWithAgent))))) -Ignore @('TrendMicro.PortalProtect.*')

        $result.Signals.EventReceiverExamples | Should -Not -Match 'TrendMicro'
        $result.Signals.EventReceiverExamples | Should -Match '^Contoso\.Intranet / Contoso\.Intranet\.ItemReceiver: 1 receiver\(s\) on 1 list\(s\)'
    }

    It 'counts nothing, and gives no example, when every receiver is ignored, and still lists them' {
        $list = New-TestList -Receiver @((New-TestReceiver -Assembly $script:Agent -Class $script:AgentClass -Type 'ItemAdding'))

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list)))) -Ignore @('TrendMicro.PortalProtect.hookWCUtility')

        $result.Signals.EventReceivers | Should -Be 0
        $result.Signals.IgnoredEventReceivers | Should -Be 1
        $result.Signals.EventReceiverExamples | Should -BeExactly ''
        @($result.Signals.EventReceiverClasses) | Should -HaveCount 1
    }

    It 'ignores a receiver by the full name of its assembly, so that the version or the key can be pinned' {
        $pinned = 'TrendMicro.PortalProtect.hookWCUtility, Version=2.5.0.0, *'
        $other = 'TrendMicro.PortalProtect.hookWCUtility, Version=9.9.9.9, *'

        (Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListWithAgent))))) -Ignore @($pinned)).Signals.IgnoredEventReceivers | Should -Be 2
        (Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListWithAgent))))) -Ignore @($other)).Signals.IgnoredEventReceivers | Should -Be 0
    }

    It 'never ignores a Microsoft receiver, which is not counted in any case, and does not count it as ignored' {
        $list = New-TestList -Receiver @((New-TestReceiver -Assembly $script:Native -Class 'Microsoft.SharePoint.Native'), (New-TestReceiver))

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list)))) -Ignore @('Microsoft.*')

        $result.Signals.EventReceivers | Should -Be 1
        $result.Signals.IgnoredEventReceivers | Should -Be 0
    }

    It 'keeps both counts exact when the detail cannot be built' {
        Mock -ModuleName SPSSiteInventory.Common -CommandName Add-SPSEventReceiverClass -MockWith { throw 'The grouping failed.' }

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListWithAgent))))) -Ignore @('TrendMicro.PortalProtect.*')

        $result.Signals.EventReceivers | Should -Be 1
        $result.Signals.IgnoredEventReceivers | Should -Be 2
        @($result.Signals.EventReceiverClasses) | Should -HaveCount 0
        $result.Warnings | Should -HaveCount 1
    }

    It 'rejects a pattern that is not valid before it reads the site collection' {
        { Get-SPSSiteCustomization -Site (New-TestSite -Web @()) -IgnoredEventReceiverAssembly @('*') } | Should -Throw -ExpectedMessage '*a pattern made only of wildcards*'
        { Get-SPSSiteCustomization -Site (New-TestSite -Web @()) -IgnoredEventReceiverAssembly @('Contoso.[') } | Should -Throw -ExpectedMessage '*which is not a valid pattern*'
    }
}

Describe 'Get-SPSSiteCustomization and the receivers by assembly' {
    BeforeAll {
        $script:Agent = 'TrendMicro.PortalProtect.hookWCUtility, Version=2.5.0.0, Culture=neutral, PublicKeyToken=3d25d8fff8a3665b'
        $script:AgentClass = 'TrendMicro.PortalProtect.hookWCUtility.PPItemEventReceiver'
        # 205 classes of one assembly come first, then an antivirus that registers 1000 receivers of one class: its group is the 206th, past the 200 groups that the detail keeps.
        $script:NewListPastTheCap = {
            $receiver = @(1..205 | ForEach-Object { New-TestReceiver -Class ('Contoso.Intranet.C{0:000}' -f $_) }) + @(1..1000 | ForEach-Object { New-TestReceiver -Assembly $script:Agent -Class $script:AgentClass })
            New-TestList -Receiver $receiver
        }
        $script:GetTotal = {
            param ($Signals, $Name)
            @($Signals.EventReceiverAssemblyTotals | Where-Object { $_.AssemblyName -eq $Name })[0]
        }
    }

    It 'gives the receivers of each assembly, whatever the cap of the detail: the totals are the ones of the count' {
        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListPastTheCap)))))

        @($result.Signals.EventReceiverClasses) | Should -HaveCount 200
        $result.Signals.EventReceivers | Should -Be 1205
        @($result.Signals.EventReceiverAssemblyTotals) | Should -HaveCount 2
        (& $script:GetTotal $result.Signals 'Contoso.Intranet').ReceiverCount | Should -Be 205
        (& $script:GetTotal $result.Signals 'TrendMicro.PortalProtect.hookWCUtility').ReceiverCount | Should -Be 1000
    }

    It 'gives the same totals when the detail cannot be built' {
        Mock -ModuleName SPSSiteInventory.Common -CommandName Add-SPSEventReceiverClass -MockWith { throw 'The grouping failed.' }

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListPastTheCap)))))

        @($result.Signals.EventReceiverClasses) | Should -HaveCount 0
        @($result.Signals.EventReceiverAssemblyTotals) | Should -HaveCount 2
        (& $script:GetTotal $result.Signals 'TrendMicro.PortalProtect.hookWCUtility').ReceiverCount | Should -Be 1000
    }

    It 'splits the assembly, and gives the site collection and whether the settings ignore it, in each row' {
        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((& $script:NewListPastTheCap))))) -Ignore @('TrendMicro.PortalProtect.*')

        $agent = & $script:GetTotal $result.Signals 'TrendMicro.PortalProtect.hookWCUtility'
        $agent.SiteUrl | Should -Be 'https://intranet.contoso.com/sites/team'
        $agent.PublicKeyToken | Should -Be '3d25d8fff8a3665b'
        $agent.ReceiverCount | Should -Be 1000
        $agent.Ignored | Should -BeTrue
        $agent.Ignored | Should -BeOfType [System.Boolean]
        $contoso = & $script:GetTotal $result.Signals 'Contoso.Intranet'
        $contoso.PublicKeyToken | Should -Be '0123456789abcdef'
        $contoso.Ignored | Should -BeFalse
        $result.Signals.EventReceivers | Should -Be 205
        $result.Signals.IgnoredEventReceivers | Should -Be 1000
    }

    It 'adds up, over the assemblies, to the receivers that are counted and the ones that are ignored, over all the lists' {
        $first = New-TestList -Title 'First' -Url '/sites/team/Lists/First' -Receiver @((New-TestReceiver), (New-TestReceiver -Type 'ItemUpdated'), (New-TestReceiver -Assembly $script:Agent -Class $script:AgentClass))
        $second = New-TestList -Title 'Second' -Url '/sites/team/Lists/Second' -Receiver @((New-TestReceiver), (New-TestReceiver -Assembly $script:Agent -Class $script:AgentClass))

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($first, $second)))) -Ignore @('TrendMicro.PortalProtect.*')

        (@($result.Signals.EventReceiverAssemblyTotals) | Measure-Object -Property ReceiverCount -Sum).Sum | Should -Be ($result.Signals.EventReceivers + $result.Signals.IgnoredEventReceivers)
        (& $script:GetTotal $result.Signals 'Contoso.Intranet').ReceiverCount | Should -Be 3
        (& $script:GetTotal $result.Signals 'TrendMicro.PortalProtect.hookWCUtility').ReceiverCount | Should -Be 2
    }

    It 'gives no total when no receiver is custom, as it gives no row' -ForEach @(
        @{ Kind = 'none' }
        @{ Kind = 'microsoft' }
        @{ Kind = 'unknown' }
    ) {
        $receiver = switch ($Kind) {
            'none' { @() }
            'microsoft' { @((New-TestReceiver -Assembly $script:Native -Class 'Microsoft.SharePoint.Native')) }
            'unknown' { @((New-TestReceiver -Assembly '' -Class 'Remote')) }
        }

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @((New-TestList -Receiver $receiver)))))

        @($result.Signals.EventReceiverAssemblyTotals) | Should -HaveCount 0
    }

    It 'keeps the versions of an assembly apart in the totals of a site collection, to be grouped by name and key afterwards' {
        $list = New-TestList -Receiver @(
            (New-TestReceiver -Assembly 'Contoso.Agent, Version=1.0.0.0, Culture=neutral, PublicKeyToken=0123456789abcdef' -Class 'A')
            (New-TestReceiver -Assembly 'Contoso.Agent, Version=2.0.0.0, Culture=neutral, PublicKeyToken=0123456789abcdef' -Class 'A')
            (New-TestReceiver -Assembly 'contoso.agent, Version=2.0.0.0, Culture=neutral, PublicKeyToken=0123456789abcdef' -Class 'B')
        )

        $result = Get-Signal -Site (New-TestSite -Web @((New-TestWeb -List @($list))))

        @($result.Signals.EventReceiverAssemblyTotals | Sort-Object -Property ReceiverCount | ForEach-Object { $_.ReceiverCount }) | Should -Be @(1, 2)
        @($result.Signals.EventReceiverAssemblyTotals | ForEach-Object { $_.AssemblyName } | Sort-Object -Unique) | Should -HaveCount 1
    }
}

# Behavior tests for the custom farm features of Get-SPSSiteCustomization: which features of the custom farm solutions a site collection activates,
# on the site collection and on its webs, and how they are named. No farm is needed.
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

    $script:HomePage = '1111aaaa-1111-1111-1111-1111bbbb1111'
    $script:Members = '2222aaaa-bbbb-cccc-dddd-22222222eeee'
    $script:Timer = '33333333-3333-3333-3333-333333333333'
    $script:Other = '99999999-9999-9999-9999-999999999999'
    $script:SiteUrl = 'https://intranet.contoso.com/sites/team'

    function New-TestFeature {
        param ([string]$Id)
        [PSCustomObject]@{ DefinitionId = [guid]$Id }
    }

    # A feature that is in the collection and that cannot be read, as a getter that fails does.
    function New-UnreadableFeature {
        $feature = [PSCustomObject]@{}
        $feature | Add-Member -MemberType ScriptProperty -Name DefinitionId -Value { throw 'The feature cannot be read.' }
        $feature
    }

    function New-TestWeb {
        param ([string]$Url = $script:SiteUrl, [string[]]$Feature = @(), [object[]]$FeatureObject = $null, [bool]$IsRootWeb = $true)
        $features = @(if ($null -ne $FeatureObject) { $FeatureObject } else { $Feature | ForEach-Object { New-TestFeature -Id $_ } })
        $web = [PSCustomObject]@{
            Url = $Url
            ContentTypes = @(); Lists = @(); WorkflowAssociations = @(); HasUniqueRoleAssignments = $false
            CustomMasterUrl = ''; Features = $features; Files = @(); IsRootWeb = $IsRootWeb; HasUniqueRoleDefinitions = $true
            RoleDefinitions = @(); Alerts = @(); AlternateCssUrl = ''; RootFolder = [PSCustomObject]@{ WelcomePage = '' }
        }
        $web | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
        $web
    }

    function New-TestSite {
        param ([string[]]$Feature = @(), [object[]]$Web = @((New-TestWeb)))
        [PSCustomObject]@{ Url = $script:SiteUrl; Features = @($Feature | ForEach-Object { New-TestFeature -Id $_ }); Solutions = @(); AllWebs = @($Web) }
    }

    function New-Catalog {
        $catalog = @{}
        $catalog[$script:HomePage] = [PSCustomObject]@{ FeatureId = $script:HomePage; FeatureName = 'Contoso.HomePage'; FeatureTitle = 'Contoso home page'; Scope = 'Web'; SolutionName = 'contoso.intranet.wsp'; IsFullTrust = $false }
        $catalog[$script:Members] = [PSCustomObject]@{ FeatureId = $script:Members; FeatureName = 'Contoso.Members'; FeatureTitle = ''; Scope = 'Site'; SolutionName = 'contoso.members.wsp'; IsFullTrust = $true }
        $catalog[$script:Timer] = [PSCustomObject]@{ FeatureId = $script:Timer; FeatureName = 'Contoso.Timer'; FeatureTitle = 'Site creation'; Scope = 'Site'; SolutionName = 'contoso.intranet.wsp'; IsFullTrust = $false }
        $catalog
    }

    function Get-Signal {
        param ($Site, [string[]]$Custom = @(), [string[]]$FullTrust = @(), $Catalog = $null)
        $warnings = @()
        $parameters = @{ Site = $Site; CustomFeatureId = $Custom; FullTrustFeatureId = $FullTrust }
        if ($null -ne $Catalog) { $parameters['CustomFeatureCatalog'] = $Catalog }
        $signals = Get-SPSSiteCustomization @parameters -WarningVariable warnings -WarningAction SilentlyContinue
        [PSCustomObject]@{ Signals = $signals; Warnings = @($warnings | ForEach-Object { [string]$_ }) }
    }
}

Describe 'Get-SPSSiteCustomization and the custom farm features' {
    It 'lists a feature of the site collection: Site scope, one activation, no web, and flags the site as before' {
        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members)) -Custom @($script:Members)

        $row = @($result.Signals.CustomFarmFeatures)
        $row | Should -HaveCount 1
        $row[0].SiteUrl | Should -Be $script:SiteUrl
        $row[0].FeatureId | Should -Be $script:Members
        $row[0].Scope | Should -Be 'Site'
        $row[0].ActivationCount | Should -Be 1
        $row[0].FirstWebUrl | Should -BeExactly ''
        $row[0].IsFullTrust | Should -BeFalse
        $result.Signals.UsesCustomFarmFeature | Should -BeTrue
        $result.Signals.UsesFullTrustCode | Should -BeFalse
        $result.Signals.CustomFarmFeatureCount | Should -Be 1
    }

    It 'gives one row for a feature of Web scope, with the number of webs that activate it and the first of them' {
        $webs = @(
            (New-TestWeb -Url $script:SiteUrl -Feature @($script:HomePage))
            (New-TestWeb -Url ($script:SiteUrl + '/a') -IsRootWeb $false)
            (New-TestWeb -Url ($script:SiteUrl + '/b') -Feature @($script:HomePage) -IsRootWeb $false)
            (New-TestWeb -Url ($script:SiteUrl + '/c') -Feature @($script:HomePage) -IsRootWeb $false)
        )

        $result = Get-Signal -Site (New-TestSite -Web $webs) -Custom @($script:HomePage)

        $row = @($result.Signals.CustomFarmFeatures)
        $row | Should -HaveCount 1
        $row[0].Scope | Should -Be 'Web'
        $row[0].ActivationCount | Should -Be 3
        $row[0].FirstWebUrl | Should -Be $script:SiteUrl
        $result.Signals.CustomFarmFeatureCount | Should -Be 1
    }

    It 'goes on reading the features of the webs when both signals are already raised, because they are listed' {
        $webs = @(1..5 | ForEach-Object { New-TestWeb -Url ('{0}/w{1}' -f $script:SiteUrl, $_) -Feature @($script:HomePage) -IsRootWeb ($_ -eq 1) })

        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members) -Web $webs) -Custom @($script:Members, $script:HomePage) -FullTrust @($script:Members)

        $result.Signals.UsesCustomFarmFeature | Should -BeTrue
        $result.Signals.UsesFullTrustCode | Should -BeTrue
        @($result.Signals.CustomFarmFeatures | Where-Object { $_.FeatureId -eq $script:HomePage })[0].ActivationCount | Should -Be 5
        $result.Signals.CustomFarmFeatureCount | Should -Be 2
    }

    It 'does not list a feature that no custom solution ships' {
        $web = New-TestWeb -Feature @($script:HomePage, $script:Other)

        $result = Get-Signal -Site (New-TestSite -Feature @($script:Other) -Web @($web)) -Custom @($script:HomePage)

        @($result.Signals.CustomFarmFeatures | ForEach-Object { $_.FeatureId }) | Should -Be @($script:HomePage)
    }

    It 'lists the features of a full-trust solution, marks their rows and raises both signals' {
        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members, $script:Timer)) -Custom @($script:Members, $script:Timer) -FullTrust @($script:Members)

        $row = @($result.Signals.CustomFarmFeatures)
        $row | Should -HaveCount 2
        @($row | Where-Object { $_.FeatureId -eq $script:Members })[0].IsFullTrust | Should -BeTrue
        @($row | Where-Object { $_.FeatureId -eq $script:Timer })[0].IsFullTrust | Should -BeFalse
        $result.Signals.UsesCustomFarmFeature | Should -BeTrue
        $result.Signals.UsesFullTrustCode | Should -BeTrue
    }

    It 'lists a feature that only the full-trust list knows, and raises the full-trust signal only' {
        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members)) -FullTrust @($script:Members)

        @($result.Signals.CustomFarmFeatures) | Should -HaveCount 1
        $result.Signals.CustomFarmFeatures[0].IsFullTrust | Should -BeTrue
        $result.Signals.UsesCustomFarmFeature | Should -BeFalse
        $result.Signals.UsesFullTrustCode | Should -BeTrue
    }

    It 'marks the row of a feature of Web scope as full-trust code when its solution is' {
        $webs = @(
            (New-TestWeb -Url $script:SiteUrl -Feature @($script:HomePage, $script:Timer))
            (New-TestWeb -Url ($script:SiteUrl + '/a') -Feature @($script:HomePage) -IsRootWeb $false)
        )

        $result = Get-Signal -Site (New-TestSite -Web $webs) -Custom @($script:HomePage, $script:Timer) -FullTrust @($script:HomePage)

        $homePage = @($result.Signals.CustomFarmFeatures | Where-Object { $_.FeatureId -eq $script:HomePage })[0]
        $homePage.Scope | Should -Be 'Web'
        $homePage.IsFullTrust | Should -BeTrue
        $homePage.ActivationCount | Should -Be 2
        @($result.Signals.CustomFarmFeatures | Where-Object { $_.FeatureId -eq $script:Timer })[0].IsFullTrust | Should -BeFalse
        $result.Signals.UsesFullTrustCode | Should -BeTrue
    }

    It 'names the features with the catalog, and counts them, names their solutions and gives the examples' {
        $web = New-TestWeb -Feature @($script:HomePage)
        $site = New-TestSite -Feature @($script:Members, $script:Timer) -Web @($web)

        $result = Get-Signal -Site $site -Custom @($script:HomePage, $script:Members, $script:Timer) -Catalog (New-Catalog)

        $row = @($result.Signals.CustomFarmFeatures)
        $row | Should -HaveCount 3
        $homePage = @($row | Where-Object { $_.FeatureId -eq $script:HomePage })[0]
        $homePage.FeatureName | Should -Be 'Contoso.HomePage'
        $homePage.FeatureTitle | Should -Be 'Contoso home page'
        $homePage.SolutionName | Should -Be 'contoso.intranet.wsp'
        $result.Signals.CustomFarmFeatureCount | Should -Be 3
        $result.Signals.CustomFarmFeatureSolutions | Should -BeExactly 'contoso.intranet.wsp; contoso.members.wsp'
        $result.Signals.CustomFarmFeatureExamples | Should -Match 'Contoso home page \(Web scope, 1 web\(s\), solution contoso\.intranet\.wsp\)'
        $result.Signals.CustomFarmFeatureExamples | Should -Match 'Contoso\.Members \(Site scope, solution contoso\.members\.wsp\)'
    }

    It 'gives the id and the scope only, and no solution, without a catalog' {
        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members)) -Custom @($script:Members)

        $result.Signals.CustomFarmFeatures[0].FeatureName | Should -BeExactly ''
        $result.Signals.CustomFarmFeatures[0].SolutionName | Should -BeExactly ''
        $result.Signals.CustomFarmFeatureSolutions | Should -BeExactly ''
        $result.Signals.CustomFarmFeatureExamples | Should -Be ('{0} (Site scope)' -f $script:Members)
    }

    It 'matches the ids without regard to case, and gives them in lower case' {
        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members)) -Custom @($script:Members.ToUpperInvariant()) -Catalog (New-Catalog)

        @($result.Signals.CustomFarmFeatures) | Should -HaveCount 1
        $result.Signals.CustomFarmFeatures[0].FeatureId | Should -BeExactly $script:Members
        $result.Signals.CustomFarmFeatures[0].SolutionName | Should -Be 'contoso.members.wsp'
    }

    It 'gives the id in lower case also when the farm gives it in upper case, and finds it in the catalog: <Scope>' -ForEach @(
        @{ Scope = 'Site' }
        @{ Scope = 'Web' }
    ) {
        $upper = [PSCustomObject]@{ DefinitionId = $script:Members.ToUpperInvariant() }
        $site = if ($Scope -eq 'Site') {
            $built = New-TestSite
            $built.Features = @($upper)
            $built
        }
        else {
            New-TestSite -Web @((New-TestWeb -FeatureObject @($upper)))
        }

        $result = Get-Signal -Site $site -Custom @($script:Members) -Catalog (New-Catalog)

        $result.Signals.CustomFarmFeatures[0].Scope | Should -Be $Scope
        $result.Signals.CustomFarmFeatures[0].FeatureId | Should -BeExactly $script:Members
        $result.Signals.CustomFarmFeatures[0].SolutionName | Should -Be 'contoso.members.wsp'
    }

    It 'gives nothing, and raises nothing, when there is no custom feature id or when the site activates none' -ForEach @(
        @{ Case = 'no id'; Custom = @() }
        @{ Case = 'ids that the site does not activate'; Custom = @('44444444-4444-4444-4444-444444444444') }
    ) {
        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members) -Web @((New-TestWeb -Feature @($script:HomePage)))) -Custom $Custom

        @($result.Signals.CustomFarmFeatures) | Should -HaveCount 0 -Because $Case
        $result.Signals.CustomFarmFeatureCount | Should -Be 0
        $result.Signals.CustomFarmFeatureSolutions | Should -BeExactly ''
        $result.Signals.CustomFarmFeatureExamples | Should -BeExactly ''
        $result.Signals.UsesCustomFarmFeature | Should -BeFalse
        $result.Signals.CustomizationInventoryComplete | Should -BeTrue
    }

    It 'keeps the features that it read, and marks the site incomplete, when a feature of the site collection cannot be read' {
        $site = New-TestSite -Feature @($script:Members)
        $site.Features = @((New-TestFeature -Id $script:Members), (New-UnreadableFeature), (New-TestFeature -Id $script:Timer))
        $web = New-TestWeb -Feature @($script:HomePage)
        $site.AllWebs = @($web)

        $result = Get-Signal -Site $site -Custom @($script:Members, $script:Timer, $script:HomePage)

        $result.Signals.CustomizationInventoryComplete | Should -BeFalse
        $result.Warnings -join "`n" | Should -Match "Could not read site-scoped features for site collection '$([regex]::Escape($script:SiteUrl))'"
        @($result.Signals.CustomFarmFeatures | ForEach-Object { $_.FeatureId } | Sort-Object) | Should -Be @($script:HomePage, $script:Members)
    }

    It 'counts the webs that it can read, and marks the site incomplete, when the features of a web cannot be read' {
        $webs = @(
            (New-TestWeb -Url ($script:SiteUrl + '/broken') -FeatureObject @((New-UnreadableFeature)) -IsRootWeb $false)
            (New-TestWeb -Url $script:SiteUrl -Feature @($script:HomePage))
            (New-TestWeb -Url ($script:SiteUrl + '/ok') -Feature @($script:HomePage) -IsRootWeb $false)
        )

        $result = Get-Signal -Site (New-TestSite -Web $webs) -Custom @($script:HomePage)

        $result.Signals.CustomizationInventoryComplete | Should -BeFalse
        @($result.Signals.CustomFarmFeatures) | Should -HaveCount 1
        $result.Signals.CustomFarmFeatures[0].ActivationCount | Should -Be 2
        $result.Signals.UsesCustomFarmFeature | Should -BeTrue
    }

    It 'keeps the other signals, marks the site incomplete and warns when the rows cannot be built' {
        Mock -ModuleName SPSSiteInventory.Common -CommandName ConvertTo-SPSCustomFeatureRow -MockWith { throw 'The rows failed.' }

        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members)) -Custom @($script:Members)

        $result.Signals.UsesCustomFarmFeature | Should -BeTrue
        $result.Signals.CustomizationInventoryComplete | Should -BeFalse
        @($result.Signals.CustomFarmFeatures) | Should -HaveCount 0
        $result.Signals.CustomFarmFeatureCount | Should -Be 0
        $result.Warnings | Should -HaveCount 1
        $result.Warnings[0] | Should -Match "Could not list the custom farm features of site collection '$([regex]::Escape($script:SiteUrl))': The rows failed\."
    }

    It 'counts the features, not the activations, and a feature of each scope once' {
        $webs = @(
            (New-TestWeb -Url $script:SiteUrl -Feature @($script:HomePage))
            (New-TestWeb -Url ($script:SiteUrl + '/a') -Feature @($script:HomePage) -IsRootWeb $false)
        )

        $result = Get-Signal -Site (New-TestSite -Feature @($script:Members, $script:Timer) -Web $webs) -Custom @($script:HomePage, $script:Members, $script:Timer)

        $result.Signals.CustomFarmFeatureCount | Should -Be 3
        (@($result.Signals.CustomFarmFeatures) | Measure-Object -Property ActivationCount -Sum).Sum | Should -Be 4
    }
}

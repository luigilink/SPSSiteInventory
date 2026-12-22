# Behavior tests for the Custom farm features section of ConvertTo-SPSInventoryHtml, and for the features in the detail of a site collection
# (pure HTML rendering, no farm needed).
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    $script:HomePage = '11111111-1111-1111-1111-111111111111'
    $script:Members = '22222222-2222-2222-2222-222222222222'
    $script:Timer = '33333333-3333-3333-3333-333333333333'

    $script:Site = [PSCustomObject]@{
        InventoryScope = 'SiteCollection'; Url = 'https://intranet/sites/team'; Title = 'Team'; WebApp = 'Intranet'
        AssessmentStatus = 'Complete'; Category = 1; CategoryName = 'Simple'; Wave = 1; WaveName = 'Quick wins'; Score = 0; Reasons = ''
    }

    function New-Row {
        param (
            [string]$Site = 'https://intranet/sites/team', [string]$Id = $script:HomePage, [string]$Name = 'Contoso.HomePage', [string]$Title = 'Contoso home page',
            [string]$Scope = 'Web', [string]$Solution = 'contoso.intranet.wsp', [bool]$FullTrust = $false, [int]$Count = 12
        )
        [PSCustomObject]@{
            SiteUrl = $Site; FeatureId = $Id; FeatureName = $Name; FeatureTitle = $Title; Scope = $Scope; SolutionName = $Solution
            IsFullTrust = $FullTrust; ActivationCount = $Count; FirstWebUrl = $Site
        }
    }

    function Get-Report {
        param ([object[]]$Row, [hashtable]$Extra = @{})
        $parameters = @{ InputObject = @($script:Site); CustomFarmFeatures = $Row }
        foreach ($key in $Extra.Keys) { $parameters[$key] = $Extra[$key] }
        ConvertTo-SPSInventoryHtml @parameters
    }

    function Get-Section {
        param ([string]$Html)
        [regex]::Match($Html, '(?s)<h2 id="custom-farm-features">.*?(?=<h2 |<div class="footer">)').Value
    }

    # The rows of one of the two tables of the section: by solution or by feature.
    function Get-TableRow {
        param ([string]$Section, [string]$Class)
        $table = [regex]::Match($Section, ('(?s)<table class="customfeatures {0}">.*?</table>' -f $Class)).Value
        @([regex]::Matches($table, '(?s)<tr><td>.*?</tr>') | ForEach-Object { $_.Value })
    }

    function Get-Cell {
        param ([string]$Row)
        @([regex]::Matches($Row, '(?s)<td[^>]*>(.*?)</td>') | ForEach-Object { $_.Groups[1].Value })
    }

    # Three site collections and three features: two solutions, one of them full-trust code.
    function New-FarmRow {
        @(
            (New-Row -Site 'https://intranet/sites/a' -Count 3)
            (New-Row -Site 'https://intranet/sites/b' -Count 5)
            (New-Row -Site 'https://intranet/sites/c' -Count 4)
            (New-Row -Site 'https://intranet/sites/a' -Id $script:Members -Name 'Contoso.Members' -Title 'Members pack' -Scope 'Site' -Solution 'contoso.members.wsp' -FullTrust $true -Count 1)
            (New-Row -Site 'https://intranet/sites/b' -Id $script:Members -Name 'Contoso.Members' -Title 'Members pack' -Scope 'Site' -Solution 'contoso.members.wsp' -FullTrust $true -Count 1)
            (New-Row -Site 'https://intranet/sites/a' -Id $script:Timer -Name 'Contoso.Timer' -Title 'Site creation' -Scope 'Site' -Solution 'contoso.intranet.wsp' -Count 1)
        )
    }
}

Describe 'ConvertTo-SPSInventoryHtml custom farm features' {
    It 'puts the new parameter after the ones that it already had' {
        $common = @('Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction', 'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable', 'WhatIf', 'Confirm')
        $name = @((Get-Command -Name ConvertTo-SPSInventoryHtml).Parameters.Keys | Where-Object { $common -notcontains $_ })
        $before = @(
            'InputObject', 'EnvName', 'Title', 'GeneratedOn', 'SolutionMap', 'SolutionPackages', 'ContentTypes', 'ManagedMetadataLists', 'Alert', 'ExternalLists',
            'BcsApplications', 'BcsInventoryComplete', 'SecureStoreApplications', 'SecureStoreInventoryComplete', 'ProfilePropertyMappings', 'ProfileInventoryComplete',
            'ExcludedPersonalSiteCount', 'ExcludedSiteMasterCount', 'MaxDetailRow', 'TargetMode', 'FileName', 'SplitThreshold', 'RowsPerPage', 'EventReceiverClasses', 'WorkflowAssociations'
        )

        @($name[0..($before.Count - 1)]) | Should -BeExactly $before
        $name[$before.Count] | Should -BeExactly 'CustomFarmFeatures'
    }

    It 'adds no section and no link when no row is given' -ForEach @(
        @{ Case = 'the parameter is left out'; Row = $null }
        @{ Case = 'an empty list'; Row = @() }
        @{ Case = 'a list that has only a null'; Row = @($null) }
    ) {
        $html = if ($null -eq $Row) { ConvertTo-SPSInventoryHtml -InputObject @($script:Site) } else { Get-Report -Row $Row }

        $html | Should -Not -Match 'custom-farm-features' -Because $Case
        $html | Should -Not -Match 'Custom farm features</h2>'
    }

    It 'adds the section, with a link in the navigation, after the farm solutions and before the packages and the event receivers' {
        $solution = [PSCustomObject]@{
            SolutionName = 'contoso.intranet.wsp'; Deployed = $true; DeploymentState = 'GlobalDeployed'; IsCustom = $true; IsFullTrustCode = $false
            ContainsCasPolicy = $false; ContainsWebApplicationResource = $false; FeatureCount = 1; FeatureScopes = @('Web'); FeatureIds = @($script:HomePage)
        }
        $package = [PSCustomObject]@{
            PackageName = 'Contoso.Intranet'; Status = 'Inspected'; Detail = ''; IsCustom = $true; IsCustomSource = 'Assembly'; IsFullTrustCode = $false
            AssemblyCount = 1; CustomAssemblyCount = 1; FeatureCount = 1; FeatureReceiverCount = 0; TargetFrameworks = @('.NETFramework,Version=v4.8')
            LegacyFrameworkAssemblyCount = 0; InFarm = $null; FarmSolutionName = ''; FarmMatch = ''; Difference = @()
        }
        $receiver = [PSCustomObject]@{
            SiteUrl = 'https://intranet/sites/team'; Assembly = 'Contoso.Intranet, Version=1.0.0.0, Culture=neutral, PublicKeyToken=0123456789abcdef'; AssemblyName = 'Contoso.Intranet'
            AssemblyVersion = '1.0.0.0'; PublicKeyToken = '0123456789abcdef'; Class = 'Contoso.Intranet.ItemReceiver'; ReceiverCount = 6; ListCount = 2
            EventTypes = 'ItemAdded'; FirstListUrl = '/sites/team/Lists/Tasks'; SolutionMatch = 'NotChecked'; FarmSolutionName = ''; PackageName = ''; Ignored = $false
        }

        $html = Get-Report -Row @((New-Row)) -Extra @{ SolutionMap = @($solution); SolutionPackages = @($package); EventReceiverClasses = @($receiver) }

        $html | Should -Match '<a href="#custom-farm-features">Custom farm features</a>'
        $html | Should -Match '<h2 id="custom-farm-features">Custom farm features</h2>'
        $html | Should -Match '<a href="#farm-solutions">Farm solutions</a>\s*<a href="#custom-farm-features">Custom farm features</a>\s*<a href="#solution-packages">'
        $html.IndexOf('id="farm-solutions"') | Should -BeLessThan $html.IndexOf('id="custom-farm-features"')
        $html.IndexOf('id="custom-farm-features"') | Should -BeLessThan $html.IndexOf('id="solution-packages"')
        $html.IndexOf('id="solution-packages"') | Should -BeLessThan $html.IndexOf('id="custom-event-receivers"')
    }

    It 'counts the features, the farm solutions and the site collections' {
        $section = Get-Section -Html (Get-Report -Row (New-FarmRow))

        $section | Should -Match '<div class="summary-total"><strong>3</strong> feature\(s\) &middot; <strong>2</strong> farm solution\(s\) &middot; <strong>3</strong> site collection\(s\)</div>'
    }

    It 'explains what the features are and where the files are' {
        $section = Get-Section -Html (Get-Report -Row @((New-Row)))

        $section | Should -Match 'the features of the custom farm solutions that the site collections activate'
        $section | Should -Match 'A feature of Site scope is activated on the site collection, and one of Web scope on each of its webs, so its activations are the webs\.'
        $section | Should -Match 'The custom farm features CSV and JSON files give each feature for each site collection\.'
    }

    It 'groups the rows by farm solution, and adds up the features, the site collections and the activations, the most used first' {
        $row = @(Get-TableRow -Section (Get-Section -Html (Get-Report -Row (New-FarmRow))) -Class 'solution')

        $row | Should -HaveCount 2
        $first = @(Get-Cell -Row $row[0])
        $first | Should -HaveCount 5
        $first[0] | Should -Be 'contoso.intranet.wsp'
        $first[1] | Should -Be '<span class="pill no">No</span>'
        $first[2] | Should -Be '2'
        $first[3] | Should -Be '3'
        $first[4] | Should -Be '13'
        $second = @(Get-Cell -Row $row[1])
        $second[0] | Should -Be 'contoso.members.wsp'
        $second[1] | Should -Be '<span class="pill yes">Yes</span>'
        $second[2] | Should -Be '1'
        $second[3] | Should -Be '2'
        $second[4] | Should -Be '2'
    }

    It 'groups the rows by feature, with the title, the name, the scope, the solution, the site collections and the activations, the most used first' {
        $row = @(Get-TableRow -Section (Get-Section -Html (Get-Report -Row (New-FarmRow))) -Class 'feature')

        $row | Should -HaveCount 3
        $homeRow = @(Get-Cell -Row $row[0])
        $homeRow | Should -HaveCount 6
        $homeRow[0] | Should -Be 'Contoso home page <span class="muted">Contoso.HomePage</span>'
        $homeRow[1] | Should -Be 'Web'
        $homeRow[2] | Should -Be 'contoso.intranet.wsp'
        $homeRow[4] | Should -Be '3'
        $homeRow[5] | Should -Be '12'
        $members = @(Get-Cell -Row $row[1])
        $members[0] | Should -Match '^Members pack '
        $members[1] | Should -Be 'Site'
        $members[3] | Should -Be '<span class="pill yes">Yes</span>'
        $members[4] | Should -Be '2'
        $members[5] | Should -Be '2'
        @(Get-Cell -Row $row[2])[0] | Should -Match '^Site creation '
    }

    It 'shows the name of a feature that has no title, and its id when it has no name, and shows no name twice' {
        $row = @(
            (New-Row -Id $script:HomePage -Title '' -Name 'Contoso.HomePage' -Count 5)
            (New-Row -Id $script:Members -Title '' -Name '' -Scope 'Site' -Count 1)
            (New-Row -Id $script:Timer -Title 'Same' -Name 'Same' -Scope 'Site' -Count 1)
        )

        $cell = @(Get-TableRow -Section (Get-Section -Html (Get-Report -Row $row)) -Class 'feature' | ForEach-Object { , @(Get-Cell -Row $_) })

        $cell[0][0] | Should -Be 'Contoso.HomePage'
        @($cell | ForEach-Object { $_[0] }) | Should -Contain $script:Members
        @($cell | ForEach-Object { $_[0] }) | Should -Contain 'Same'
    }

    It 'says that a feature or a solution has no name when the catalog could not name it' {
        $row = @((New-Row -Title '' -Name '' -Solution ''))

        $section = Get-Section -Html (Get-Report -Row $row)

        @(Get-Cell -Row (@(Get-TableRow -Section $section -Class 'solution')[0]))[0] | Should -Be '<span class="muted">not named</span>'
        @(Get-Cell -Row (@(Get-TableRow -Section $section -Class 'feature')[0]))[2] | Should -Be '<span class="muted">-</span>'
        $section | Should -Match '<strong>0</strong> farm solution\(s\)'
    }

    It 'reads IsFullTrust as the text True too, which is what a row read from a CSV file has' -ForEach @(
        @{ Value = 'True'; Pills = 1 }
        @{ Value = 'False'; Pills = 0 }
    ) {
        $row = New-Row
        $row.IsFullTrust = $Value

        $cell = @(Get-Cell -Row (@(Get-TableRow -Section (Get-Section -Html (Get-Report -Row @($row))) -Class 'solution')[0]))

        $cell[1] | Should -Be $(if ($Pills -eq 1) { '<span class="pill yes">Yes</span>' } else { '<span class="pill no">No</span>' })
    }

    It 'encodes the text of the rows, which comes from the farm' {
        $row = @(New-Row -Title '<script>alert(1)</script>' -Name '"x"<b>' -Solution '<img src=x onerror=alert(1)>')

        $section = Get-Section -Html (Get-Report -Row $row)

        $section | Should -Not -Match '<script>'
        $section | Should -Not -Match '<img '
        $section | Should -Not -Match '<b>'
        $section | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt;'
        $section | Should -Match '&lt;img src=x onerror=alert\(1\)&gt;'
        $section | Should -Match '&quot;x&quot;&lt;b&gt;'
    }

    It 'shows at most MaxDetailRow farm solutions and features, and says how many are not shown' {
        $row = 1..4 | ForEach-Object { New-Row -Id ('aaaaaaaa-0000-0000-0000-00000000000{0}' -f $_) -Title ('Feature {0}' -f $_) -Solution ('s{0}.wsp' -f $_) -Count $_ }

        $section = Get-Section -Html (Get-Report -Row $row -Extra @{ MaxDetailRow = 2 })

        @(Get-TableRow -Section $section -Class 'solution') | Should -HaveCount 2
        @(Get-TableRow -Section $section -Class 'feature') | Should -HaveCount 2
        $section | Should -Match '<p class="muted">Showing the first 2 of 4 farm solutions\. The custom farm features CSV and JSON files list the others, by site collection\.</p>'
        $section | Should -Match '<p class="muted">Showing the first 2 of 4 features\. The custom farm features CSV and JSON files list the others, by site collection\.</p>'
    }

    It 'shows no note when every farm solution and feature is shown' {
        (Get-Section -Html (Get-Report -Row (New-FarmRow))) | Should -Not -Match 'Showing the first'
    }

    It 'puts the section in the entry page of a split report, and not in the table pages' {
        $site = 1..3 | ForEach-Object { [PSCustomObject]@{ InventoryScope = 'SiteCollection'; Url = "https://intranet/sites/s$_"; Title = "s$_"; WebApp = 'Intranet'; AssessmentStatus = 'Complete'; Category = 1; CategoryName = 'Simple'; Wave = 1; WaveName = 'Quick wins'; Score = 0; Reasons = '' } }

        $pages = @(ConvertTo-SPSInventoryHtml -InputObject $site -CustomFarmFeatures @((New-Row)) -FileName 'report.html' -SplitThreshold 1 -RowsPerPage 50)

        $pages.Count | Should -BeGreaterThan 1
        ($pages | Where-Object { $_.Kind -eq 'Entry' }).Html | Should -Match 'id="custom-farm-features"'
        foreach ($page in @($pages | Where-Object { $_.Kind -eq 'Sites' })) {
            $page.Html | Should -Not -Match 'id="custom-farm-features"'
        }
    }

    It 'names the features and the solutions in the detail of a site collection that activates some' {
        $site = $script:Site.PSObject.Copy()
        $site | Add-Member -NotePropertyName UsesCustomFarmFeature -NotePropertyValue $true
        $site | Add-Member -NotePropertyName CustomFarmFeatureCount -NotePropertyValue 3
        $site | Add-Member -NotePropertyName CustomFarmFeatureSolutions -NotePropertyValue 'contoso.intranet.wsp; contoso.members.wsp'
        $site | Add-Member -NotePropertyName CustomFarmFeatureExamples -NotePropertyValue 'Contoso home page (Web scope, 12 web(s), solution contoso.intranet.wsp)'

        $html = ConvertTo-SPSInventoryHtml -InputObject @($site)

        $html | Should -Match '<dt>Custom farm features activated</dt>'
        $html | Should -Match '<dt>Custom farm solutions</dt>'
        $html | Should -Match 'Contoso home page \(Web scope, 12 web\(s\), solution contoso\.intranet\.wsp\)'
        $html | Should -Match 'contoso\.intranet\.wsp; contoso\.members\.wsp'
    }
}

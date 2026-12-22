# Behavior tests for the custom farm feature rows of a site collection: Add-SPSCustomFeatureActivation (the entries), ConvertTo-SPSCustomFeatureRow
# (the rows of the report) and Get-SPSCustomFeatureExample (the examples of the record). Pure, no farm needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    $script:HomePage = '11111111-1111-1111-1111-111111111111'
    $script:Members = '22222222-2222-2222-2222-222222222222'
    $script:Timer = '33333333-3333-3333-3333-333333333333'

    function New-Table {
        [System.Collections.Generic.Dictionary[System.String, System.Object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    }

    function Add-Activation {
        param ($Table, [string]$Id = $script:HomePage, [string]$Scope = 'Web', [string]$WebUrl = '', [bool]$FullTrust = $false)
        & $script:Module { param ($T, $I, $S, $W, $F) Add-SPSCustomFeatureActivation -Table $T -FeatureId $I -Scope $S -WebUrl $W -IsFullTrust $F } $Table $Id $Scope $WebUrl $FullTrust
    }

    function New-Catalog {
        $catalog = @{}
        $catalog[$script:HomePage] = [PSCustomObject]@{ FeatureId = $script:HomePage; FeatureName = 'Contoso.HomePage'; FeatureTitle = 'Contoso home page'; Scope = 'Web'; SolutionName = 'contoso.intranet.wsp'; IsFullTrust = $false }
        $catalog[$script:Members] = [PSCustomObject]@{ FeatureId = $script:Members; FeatureName = 'Contoso.Members'; FeatureTitle = ''; Scope = 'Site'; SolutionName = 'contoso.members.wsp'; IsFullTrust = $true }
        $catalog
    }

    function Get-Row {
        param ($Table, [string]$Site = 'https://intranet/sites/team', $Catalog = $null)
        if ($null -eq $Catalog) {
            @(& $script:Module { param ($T, $S) ConvertTo-SPSCustomFeatureRow -Table $T -SiteUrl $S } $Table $Site)
        }
        else {
            @(& $script:Module { param ($T, $S, $C) ConvertTo-SPSCustomFeatureRow -Table $T -SiteUrl $S -Catalog $C } $Table $Site $Catalog)
        }
    }

    function New-Row {
        param ([string]$Id = $script:HomePage, [string]$Title = '', [string]$Name = '', [string]$Scope = 'Web', [string]$Solution = '', [int]$Count = 1)
        [PSCustomObject]@{ SiteUrl = 'https://intranet/sites/team'; FeatureId = $Id; FeatureName = $Name; FeatureTitle = $Title; Scope = $Scope; SolutionName = $Solution; IsFullTrust = $false; ActivationCount = $Count; FirstWebUrl = '' }
    }

    function Get-Example {
        param ([object[]]$Row, [int]$Maximum = 0)
        if ($Maximum -gt 0) {
            & $script:Module { param ($R, $M) Get-SPSCustomFeatureExample -Row $R -Maximum $M } $Row $Maximum
        }
        else {
            & $script:Module { param ($R) Get-SPSCustomFeatureExample -Row $R } $Row
        }
    }
}

Describe 'Add-SPSCustomFeatureActivation' {
    It 'makes an entry for the first activation, with one activation and the web' {
        $table = New-Table

        Add-Activation -Table $table -WebUrl 'https://intranet/sites/team' -FullTrust $true

        $table.Count | Should -Be 1
        $entry = @($table.Values)[0]
        $entry.FeatureId | Should -Be $script:HomePage
        $entry.Scope | Should -Be 'Web'
        $entry.ActivationCount | Should -Be 1
        $entry.FirstWebUrl | Should -Be 'https://intranet/sites/team'
        $entry.IsFullTrust | Should -BeTrue
    }

    It 'counts the next activations in the same entry and keeps the first web, so a thousand webs are one entry' {
        $table = New-Table

        foreach ($web in 1..1000) { Add-Activation -Table $table -WebUrl ('https://intranet/sites/team/w{0}' -f $web) }

        $table.Count | Should -Be 1
        @($table.Values)[0].ActivationCount | Should -Be 1000
        @($table.Values)[0].FirstWebUrl | Should -Be 'https://intranet/sites/team/w1'
    }

    It 'keeps the Site scope and the Web scope of a feature apart, and two features apart' {
        $table = New-Table

        Add-Activation -Table $table -Scope 'Site'
        Add-Activation -Table $table -Scope 'Web' -WebUrl 'https://intranet/sites/team'
        Add-Activation -Table $table -Id $script:Members -Scope 'Site'

        $table.Count | Should -Be 3
    }

    It 'does not tell the case of an id from another' {
        $table = New-Table

        Add-Activation -Table $table -Id $script:HomePage
        Add-Activation -Table $table -Id $script:HomePage.ToUpperInvariant()

        $table.Count | Should -Be 1
        @($table.Values)[0].ActivationCount | Should -Be 2
    }

    It 'takes no web for a feature of the site collection' {
        $table = New-Table

        Add-Activation -Table $table -Scope 'Site'

        @($table.Values)[0].FirstWebUrl | Should -BeExactly ''
        @($table.Values)[0].ActivationCount | Should -Be 1
    }

    It 'rejects a scope that is not Site or Web' {
        { Add-Activation -Table (New-Table) -Scope 'Farm' } | Should -Throw
    }
}

Describe 'ConvertTo-SPSCustomFeatureRow' {
    It 'gives no row for no entry' {
        (Get-Row -Table (New-Table) -Catalog (New-Catalog)).Count | Should -Be 0
    }

    It 'gives a row for each feature and scope, with the names of the catalog and the counts of the entries' {
        $table = New-Table
        Add-Activation -Table $table -WebUrl 'https://intranet/sites/team'
        Add-Activation -Table $table -WebUrl 'https://intranet/sites/team/sub'
        Add-Activation -Table $table -Id $script:Members -Scope 'Site' -FullTrust $true

        $row = @(Get-Row -Table $table -Catalog (New-Catalog))

        $row | Should -HaveCount 2
        $web = @($row | Where-Object { $_.FeatureId -eq $script:HomePage })[0]
        $web.SiteUrl | Should -Be 'https://intranet/sites/team'
        $web.FeatureName | Should -Be 'Contoso.HomePage'
        $web.FeatureTitle | Should -Be 'Contoso home page'
        $web.Scope | Should -Be 'Web'
        $web.SolutionName | Should -Be 'contoso.intranet.wsp'
        $web.IsFullTrust | Should -BeFalse
        $web.ActivationCount | Should -Be 2
        $web.FirstWebUrl | Should -Be 'https://intranet/sites/team'
        $site = @($row | Where-Object { $_.FeatureId -eq $script:Members })[0]
        $site.Scope | Should -Be 'Site'
        $site.IsFullTrust | Should -BeTrue
        $site.ActivationCount | Should -Be 1
        $site.FirstWebUrl | Should -BeExactly ''
    }

    It 'gives the id and the scope, and empty names, without a catalog or for a feature that it does not list' -ForEach @(
        @{ Case = 'no catalog'; WithCatalog = $false }
        @{ Case = 'a catalog without the feature'; WithCatalog = $true }
    ) {
        $table = New-Table
        Add-Activation -Table $table -Id $script:Timer -Scope 'Site'

        $row = if ($WithCatalog) { @(Get-Row -Table $table -Catalog (New-Catalog)) } else { @(Get-Row -Table $table) }

        $row | Should -HaveCount 1
        $row[0].FeatureId | Should -Be $script:Timer
        $row[0].Scope | Should -Be 'Site'
        $row[0].FeatureName | Should -BeExactly '' -Because $Case
        $row[0].FeatureTitle | Should -BeExactly ''
        $row[0].SolutionName | Should -BeExactly ''
    }

    It 'puts the rows of a solution together, by title, or by name when there is no title, then by id' {
        $catalog = @{}
        $catalog['aaaaaaaa-0000-0000-0000-000000000001'] = [PSCustomObject]@{ FeatureName = 'Zeta'; FeatureTitle = ''; SolutionName = 'b.wsp' }
        $catalog['aaaaaaaa-0000-0000-0000-000000000002'] = [PSCustomObject]@{ FeatureName = 'Ignored'; FeatureTitle = 'Alpha'; SolutionName = 'b.wsp' }
        $catalog['aaaaaaaa-0000-0000-0000-000000000003'] = [PSCustomObject]@{ FeatureName = 'Mid'; FeatureTitle = 'Mid'; SolutionName = 'a.wsp' }
        $table = New-Table
        foreach ($id in $catalog.Keys) { Add-Activation -Table $table -Id $id -Scope 'Site' }

        $row = @(Get-Row -Table $table -Catalog $catalog)

        @($row | ForEach-Object { '{0}/{1}' -f $_.SolutionName, $(if ($_.FeatureTitle) { $_.FeatureTitle } else { $_.FeatureName }) }) | Should -Be @('a.wsp/Mid', 'b.wsp/Alpha', 'b.wsp/Zeta')
    }
}

Describe 'Get-SPSCustomFeatureExample' {
    It 'gives an empty text for no row' -ForEach @(
        @{ Row = @() }
        @{ Row = $null }
        @{ Row = @($null) }
    ) {
        Get-Example -Row $Row | Should -BeExactly ''
    }

    It 'says the title, the scope, the webs of a feature of Web scope and the solution, as the others do' {
        $row = @(
            (New-Row -Title 'Contoso home page' -Name 'Contoso.HomePage' -Scope 'Web' -Solution 'contoso.intranet.wsp' -Count 12)
            (New-Row -Id $script:Members -Title 'Members pack' -Scope 'Site' -Solution 'contoso.members.wsp')
        )

        Get-Example -Row $row | Should -BeExactly 'Contoso home page (Web scope, 12 web(s), solution contoso.intranet.wsp); Members pack (Site scope, solution contoso.members.wsp)'
    }

    It 'names a feature that has no title by its name, and one that has no name by its id' {
        $row = @(
            (New-Row -Name 'Contoso.HomePage' -Count 5)
            (New-Row -Id $script:Timer -Scope 'Site')
        )

        Get-Example -Row $row | Should -BeExactly ('Contoso.HomePage (Web scope, 5 web(s)); {0} (Site scope)' -f $script:Timer)
    }

    It 'gives the five features that most webs activate, the most first, and no more' {
        $row = 1..8 | ForEach-Object { New-Row -Id ('aaaaaaaa-0000-0000-0000-00000000000{0}' -f $_) -Title ('Feature {0}' -f $_) -Count $_ }

        $text = Get-Example -Row $row

        @($text -split '; ') | Should -HaveCount 5
        $text | Should -Match '^Feature 8 \(Web scope, 8 web\(s\)\); Feature 7 '
        $text | Should -Not -Match 'Feature 3'
        @((Get-Example -Row $row -Maximum 2) -split '; ') | Should -HaveCount 2
    }

    It 'orders the features that the same number of webs activate by solution, then by title' {
        $row = @(
            (New-Row -Id $script:HomePage -Title 'B feature' -Solution 'a.wsp')
            (New-Row -Id $script:Members -Title 'A feature' -Solution 'b.wsp')
            (New-Row -Id $script:Timer -Title 'A feature' -Solution 'a.wsp')
        )

        @((Get-Example -Row $row) -split '; ' | ForEach-Object { (($_ -split ' \(')[0]) + '/' + (($_ -replace '^.*solution ', '').TrimEnd(')')) }) | Should -Be @('A feature/a.wsp', 'B feature/a.wsp', 'A feature/b.wsp')
    }
}

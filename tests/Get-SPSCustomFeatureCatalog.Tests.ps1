# Behavior tests for Get-SPSCustomFeatureCatalog: the features of the custom farm solutions, named (pure, no farm needed).
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    $script:HomePage = '11111111-1111-1111-1111-111111111111'
    $script:Members = '22222222-2222-2222-2222-222222222222'
    $script:Reports = '33333333-3333-3333-3333-333333333333'

    function New-Feature {
        param ([string]$Id, [string]$Name = '', [string]$Title = '', [string]$Scope = 'Web')
        [PSCustomObject]@{ Id = $Id; Name = $Name; Title = $Title; Scope = $Scope }
    }

    # An entry of the farm-solution map. The features are the ones that the farm lists for the solution.
    function New-Solution {
        param ([string]$Name = 'contoso.intranet.wsp', [bool]$Custom = $true, [bool]$FullTrust = $false, [object[]]$Feature = @(), [bool]$WithDetails = $true)
        [PSCustomObject]@{
            SolutionName = $Name; IsCustom = $Custom; IsFullTrustCode = $FullTrust
            FeatureIds = @($Feature | ForEach-Object { $_.Id }); FeatureDetails = $(if ($WithDetails) { @($Feature) } else { @() })
        }
    }

    # A feature of a package, as Get-SPSExpandedPackageInfo gives it: the folder of its manifest, its id, its scope and its raw title.
    function New-PackageFeature {
        param ([string]$Id, [string]$Location = 'Contoso.HomePage\Feature.xml', [string]$Title = '', [string]$Scope = 'Web')
        [PSCustomObject]@{ Location = $Location; Id = $Id; Scope = $Scope; Title = $Title }
    }

    function Get-Catalog {
        param ($Map, $Package = @())
        & $script:Module { param ($M, $P) Get-SPSCustomFeatureCatalog -SolutionMap $M -SolutionPackages $P } $Map $Package
    }
}

Describe 'Get-SPSCustomFeatureCatalog' {
    It 'names each feature of a custom solution: its name, its title, its scope and its solution' {
        $solution = New-Solution -Feature @((New-Feature -Id $script:HomePage -Name 'Contoso.HomePage' -Title 'Contoso home page' -Scope 'Web'), (New-Feature -Id $script:Members -Name 'Contoso.Members' -Title 'Members pack' -Scope 'Site'))

        $catalog = Get-Catalog -Map @($solution)

        $catalog.Count | Should -Be 2
        $entry = $catalog[$script:HomePage]
        $entry.FeatureId | Should -Be $script:HomePage
        $entry.FeatureName | Should -Be 'Contoso.HomePage'
        $entry.FeatureTitle | Should -Be 'Contoso home page'
        $entry.Scope | Should -Be 'Web'
        $entry.SolutionName | Should -Be 'contoso.intranet.wsp'
        $entry.IsFullTrust | Should -BeFalse
        $catalog[$script:Members].Scope | Should -Be 'Site'
    }

    It 'says whether the solution of a feature is full-trust code' {
        $declarative = New-Solution -Name 'contoso.declarative.wsp' -Feature @((New-Feature -Id $script:HomePage))
        $fullTrust = New-Solution -Name 'contoso.code.wsp' -FullTrust $true -Feature @((New-Feature -Id $script:Members))

        $catalog = Get-Catalog -Map @($declarative, $fullTrust)

        $catalog[$script:HomePage].IsFullTrust | Should -BeFalse
        $catalog[$script:Members].IsFullTrust | Should -BeTrue
        $catalog[$script:Members].IsFullTrust | Should -BeOfType [System.Boolean]
    }

    It 'leaves out the features of a solution that is not custom' {
        $microsoft = New-Solution -Name 'microsoft.sharepoint.wsp' -Custom $false -Feature @((New-Feature -Id $script:Reports))
        $custom = New-Solution -Feature @((New-Feature -Id $script:HomePage))

        $catalog = Get-Catalog -Map @($microsoft, $custom)

        $catalog.ContainsKey($script:Reports) | Should -BeFalse
        $catalog.ContainsKey($script:HomePage) | Should -BeTrue
    }

    It 'names the feature by its id and its solution only when the map has no detail for it' {
        $solution = New-Solution -Feature @((New-Feature -Id $script:HomePage)) -WithDetails $false

        $entry = (Get-Catalog -Map @($solution))[$script:HomePage]

        $entry.FeatureName | Should -BeExactly ''
        $entry.FeatureTitle | Should -BeExactly ''
        $entry.Scope | Should -BeExactly ''
        $entry.SolutionName | Should -Be 'contoso.intranet.wsp'
    }

    It 'keeps the first solution when two list the same feature' {
        $first = New-Solution -Name 'first.wsp' -Feature @((New-Feature -Id $script:HomePage -Title 'First'))
        $second = New-Solution -Name 'second.wsp' -Feature @((New-Feature -Id $script:HomePage -Title 'Second'))

        $entry = (Get-Catalog -Map @($first, $second))[$script:HomePage]

        $entry.SolutionName | Should -Be 'first.wsp'
        $entry.FeatureTitle | Should -Be 'First'
    }

    It 'finds a feature whatever the case of its id' {
        $catalog = Get-Catalog -Map @((New-Solution -Feature @((New-Feature -Id $script:HomePage))))

        $catalog.ContainsKey($script:HomePage.ToUpperInvariant()) | Should -BeTrue
        $catalog[$script:HomePage.ToUpperInvariant()].FeatureId | Should -Be $script:HomePage
    }

    It 'gives an empty catalog for a map that has nothing to list' -ForEach @(
        @{ Case = 'an empty map'; Map = @() }
        @{ Case = 'a null map'; Map = $null }
        @{ Case = 'a map of null entries'; Map = @($null) }
        @{ Case = 'a solution without feature'; Map = @([PSCustomObject]@{ SolutionName = 'x.wsp'; IsCustom = $true; IsFullTrustCode = $false; FeatureIds = @(); FeatureDetails = @() }) }
    ) {
        (Get-Catalog -Map $Map).Count | Should -Be 0 -Because $Case
    }

    It 'fills from the package what the farm does not give: the title, the name of the folder and the scope' {
        $solution = New-Solution -Feature @((New-Feature -Id $script:HomePage -Scope ''))
        $package = [PSCustomObject]@{ PackageName = 'contoso.intranet.wsp'; Features = @((New-PackageFeature -Id $script:HomePage -Location 'Contoso.HomePage\Feature.xml' -Title 'Home page of the package' -Scope 'Web')) }

        $entry = (Get-Catalog -Map @($solution) -Package @($package))[$script:HomePage]

        $entry.FeatureTitle | Should -Be 'Home page of the package'
        $entry.FeatureName | Should -Be 'Contoso.HomePage'
        $entry.Scope | Should -Be 'Web'
    }

    It 'does not replace what the farm gives with what the package says' {
        $solution = New-Solution -Feature @((New-Feature -Id $script:HomePage -Name 'Farm.Name' -Title 'Farm title' -Scope 'Site'))
        $package = [PSCustomObject]@{ Features = @((New-PackageFeature -Id $script:HomePage -Location 'Package.Name\Feature.xml' -Title 'Package title' -Scope 'Web')) }

        $entry = (Get-Catalog -Map @($solution) -Package @($package))[$script:HomePage]

        $entry.FeatureTitle | Should -Be 'Farm title'
        $entry.FeatureName | Should -Be 'Farm.Name'
        $entry.Scope | Should -Be 'Site'
    }

    It 'does not take the resource reference of a package for a title' -ForEach @(
        @{ Title = '$Resources:Contoso.Intranet,Feature_Title;' }
        @{ Title = '$resources:core,HomePage;' }
        @{ Title = '' }
    ) {
        $solution = New-Solution -Feature @((New-Feature -Id $script:HomePage))
        $package = [PSCustomObject]@{ Features = @((New-PackageFeature -Id $script:HomePage -Title $Title)) }

        (Get-Catalog -Map @($solution) -Package @($package))[$script:HomePage].FeatureTitle | Should -BeExactly ''
    }

    It 'reads the folder of a manifest whatever the separator of its location' -ForEach @(
        @{ Location = 'Contoso.HomePage\Feature.xml' }
        @{ Location = 'Contoso.HomePage/Feature.xml' }
    ) {
        $solution = New-Solution -Feature @((New-Feature -Id $script:HomePage))
        $package = [PSCustomObject]@{ Features = @((New-PackageFeature -Id $script:HomePage -Location $Location)) }

        (Get-Catalog -Map @($solution) -Package @($package))[$script:HomePage].FeatureName | Should -Be 'Contoso.HomePage'
    }

    It 'ignores the features of a package that the catalog does not list, and the packages that have none' {
        $solution = New-Solution -Feature @((New-Feature -Id $script:HomePage))
        $package = @(
            [PSCustomObject]@{ Features = @((New-PackageFeature -Id $script:Reports -Title 'Not custom')) }
            [PSCustomObject]@{ Features = @() }
            [PSCustomObject]@{ Name = 'a package without Features' }
            $null
        )

        $catalog = Get-Catalog -Map @($solution) -Package $package

        $catalog.Count | Should -Be 1
        $catalog.ContainsKey($script:Reports) | Should -BeFalse
    }
}

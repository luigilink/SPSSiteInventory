# Behavior tests for Test-SPSLightScanSite and Get-SPSLightScanSummary: which site collections are read with the light
# profile, and what the log says about it before the scan (pure, no farm needed).
BeforeAll {
    $repoRoot   = Split-Path -Path $PSScriptRoot -Parent
    $modulePath = Join-Path -Path $repoRoot -ChildPath 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1'
    Import-Module -Name $modulePath -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Test-Light {
        param ([object]$Option, [object]$SizeGB)
        & $script:Module { param ($Opt, $Size) Test-SPSLightScanSite -Option $Opt -SizeGB $Size } $Option $SizeGB
    }

    function Get-Summary {
        param ([object]$Inventory, [object]$Option)
        & $script:Module { param ($Items, $Opt) Get-SPSLightScanSummary -Inventory $Items -Option $Opt } $Inventory $Option
    }

    $script:On = & $script:Module { Get-SPSLightScanOption -Settings @{ AboveSizeGB = 10; Exclude = @('FileVersionCount') } }
    $script:Off = & $script:Module { Get-SPSLightScanOption }
}

Describe 'Test-SPSLightScanSite' {
    It 'is light when the size reaches the threshold, and not below it: <Size>' -ForEach @(
        @{ Size = 10; Expected = $true }
        @{ Size = 10.0001; Expected = $true }
        @{ Size = 1500; Expected = $true }
        @{ Size = 9.9999; Expected = $false }
        @{ Size = 0; Expected = $false }
    ) {
        Test-Light -Option $script:On -SizeGB $Size | Should -Be $Expected
    }

    It 'is not light when the size is not known or not a number: <Name>' -ForEach @(
        @{ Name = 'null'; Size = $null }
        @{ Name = 'text'; Size = 'big' }
        @{ Name = 'a boolean'; Size = $true }
        @{ Name = 'NaN'; Size = [double]::NaN }
        @{ Name = 'infinity'; Size = [double]::PositiveInfinity }
    ) {
        Test-Light -Option $script:On -SizeGB $Size | Should -BeFalse
    }

    It 'reads a size that comes as text' {
        Test-Light -Option $script:On -SizeGB '12.5' | Should -BeTrue
    }

    It 'does not take a boolean for the size 1, which is what it converts to' {
        $low = & $script:Module { Get-SPSLightScanOption -Settings @{ AboveSizeGB = 0.5; Exclude = @('FileVersionCount') } }

        Test-Light -Option $low -SizeGB $true | Should -BeFalse
        Test-Light -Option $low -SizeGB 1 | Should -BeTrue
    }

    It 'is never light when the light scan is off, or there is no option' {
        Test-Light -Option $script:Off -SizeGB 99999 | Should -BeFalse
        Test-Light -Option $null -SizeGB 99999 | Should -BeFalse
    }
}

Describe 'Get-SPSLightScanSummary' {
    BeforeAll {
        $script:Fifty = & $script:Module { Get-SPSLightScanOption -Settings @{ AboveSizeGB = 50; Exclude = @('FileVersionCount') } }
    }

    It 'counts the site collections that reach the size, and the content that they hold and that the inventory holds' {
        $inventory = @(
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 400 }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 10 }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 50.5 }
        )

        $summary = Get-Summary -Inventory $inventory -Option $script:Fifty

        $summary.SiteCount | Should -Be 3
        $summary.LightSiteCount | Should -Be 2
        $summary.LightGB | Should -Be 450.5
        $summary.TotalGB | Should -Be 460.5
    }

    It 'does not count a web application row, whatever its size, and takes a record without InventoryScope for a site collection' {
        $inventory = @(
            [PSCustomObject]@{ InventoryScope = 'WebApplication'; SizeGB = 999 }
            [PSCustomObject]@{ SizeGB = 60 }
        )

        $summary = Get-Summary -Inventory $inventory -Option $script:Fifty

        $summary.SiteCount | Should -Be 1
        $summary.LightSiteCount | Should -Be 1
        $summary.TotalGB | Should -Be 60
    }

    It 'counts a size that is not known as 0 GB, and not as light' {
        $inventory = @(
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = $null }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 'big' }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 80 }
        )

        $summary = Get-Summary -Inventory $inventory -Option $script:Fifty

        $summary.SiteCount | Should -Be 3
        $summary.LightSiteCount | Should -Be 1
        $summary.TotalGB | Should -Be 80
    }

    It 'counts a size that is not a finite number as 0 GB, so that it does not spoil the totals' {
        $inventory = @(
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = [double]::NaN }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = [double]::PositiveInfinity }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 70 }
        )

        $summary = Get-Summary -Inventory $inventory -Option $script:Fifty

        $summary.TotalGB | Should -Be 70
        $summary.LightGB | Should -Be 70
        $summary.LightSiteCount | Should -Be 1
    }

    It 'counts a boolean as 0 GB and not as the size 1' {
        $summary = Get-Summary -Inventory @([PSCustomObject]@{ SizeGB = $true }, [PSCustomObject]@{ SizeGB = 3 }) -Option (& $script:Module { Get-SPSLightScanOption -Settings @{ AboveSizeGB = 0.5; Exclude = @('FileVersionCount') } })

        $summary.SiteCount | Should -Be 2
        $summary.LightSiteCount | Should -Be 1
        $summary.TotalGB | Should -Be 3
    }

    It 'does not round the sizes: the log rounds them for display' {
        $summary = Get-Summary -Inventory @([PSCustomObject]@{ SizeGB = 1.234 }, [PSCustomObject]@{ SizeGB = 1.234 }) -Option (& $script:Module { Get-SPSLightScanOption -Settings @{ AboveSizeGB = 1; Exclude = @('FileVersionCount') } })

        $summary.LightGB | Should -Be 2.468
        $summary.TotalGB | Should -Be 2.468
    }

    It 'gives the share of the content that the light site collections hold from the sizes as they are, so that small sizes are not rounded together' {
        $inventory = @(
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 0.0051 }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 0.0048 }
        )
        $option = & $script:Module { Get-SPSLightScanOption -Settings @{ AboveSizeGB = 0.005; Exclude = @('FileVersionCount') } }

        $summary = Get-Summary -Inventory $inventory -Option $option

        $summary.LightSiteCount | Should -Be 1
        $summary.LightGB | Should -Be 0.0051
        [Math]::Abs($summary.TotalGB - 0.0099) | Should -BeLessThan 0.000000001
        [Math]::Round($summary.LightSharePercent, 4) | Should -Be 51.5152
    }

    It 'gives the share as a percentage of the inventory, and 0 when the inventory holds nothing or no site collection is light' {
        $inventory = @(
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 400 }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 10 }
            [PSCustomObject]@{ InventoryScope = 'SiteCollection'; SizeGB = 50.5 }
        )

        $some = Get-Summary -Inventory $inventory -Option $script:Fifty
        $off = Get-Summary -Inventory $inventory -Option $script:Off
        $empty = Get-Summary -Inventory @() -Option $script:Fifty
        $zero = Get-Summary -Inventory @([PSCustomObject]@{ SizeGB = 0 }) -Option $script:Fifty

        [Math]::Round($some.LightSharePercent, 4) | Should -Be 97.8284
        $off.LightSharePercent | Should -Be 0
        $empty.LightSharePercent | Should -Be 0
        $zero.LightSharePercent | Should -Be 0
    }

    It 'finds no light site collection when the light scan is off, and nothing in an empty inventory' {
        $summary = Get-Summary -Inventory @([PSCustomObject]@{ SizeGB = 9999 }) -Option $script:Off
        $empty = Get-Summary -Inventory @() -Option $script:Fifty

        $summary.LightSiteCount | Should -Be 0
        $summary.SiteCount | Should -Be 1
        $empty.SiteCount | Should -Be 0
        $empty.LightSiteCount | Should -Be 0
        $empty.TotalGB | Should -Be 0
    }
}

# Behavior tests for Get-SPSEventReceiverDominance: the assembly that makes more than half of the event receivers (pure, no farm needed).
BeforeAll {
    $repoRoot   = Split-Path -Path $PSScriptRoot -Parent
    $modulePath = Join-Path -Path $repoRoot -ChildPath 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1'
    Import-Module -Name $modulePath -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function New-Row {
        param ([string]$Name = 'TrendMicro.PortalProtect.hookWCUtility', [string]$Token = '3d25d8fff8a3665b', [string]$Class = 'TrendMicro.PPItemEventReceiver', [int]$Receivers = 100, [string]$Site = 'https://intranet/sites/a', [bool]$Ignored = $false)
        [PSCustomObject]@{
            SiteUrl = $Site; Assembly = ('{0}, Version=1.0.0.0, Culture=neutral, PublicKeyToken={1}' -f $Name, $Token); AssemblyName = $Name
            PublicKeyToken = $Token; Class = $Class; ReceiverCount = $Receivers; Ignored = $Ignored
        }
    }

    function Get-Dominance {
        param ([object[]]$Row, [int]$Minimum = 0)
        if ($Minimum -gt 0) {
            & $script:Module { param ($Rows, $Min) Get-SPSEventReceiverDominance -Row $Rows -MinimumReceiver $Min } $Row $Minimum
        }
        else {
            & $script:Module { param ($Rows) Get-SPSEventReceiverDominance -Row $Rows } $Row
        }
    }
}

Describe 'Get-SPSEventReceiverDominance' {
    It 'finds the assembly that makes more than half of the receivers, with its share and its site collections' {
        $rows = @(
            (New-Row -Receivers 600 -Site 'https://intranet/sites/a')
            (New-Row -Receivers 300 -Site 'https://intranet/sites/b')
            (New-Row -Name 'Contoso.Intranet' -Token '0123456789abcdef' -Class 'Contoso.Receiver' -Receivers 100 -Site 'https://intranet/sites/a')
        )

        $result = Get-Dominance -Row $rows

        $result.AssemblyName | Should -Be 'TrendMicro.PortalProtect.hookWCUtility'
        $result.PublicKeyToken | Should -Be '3d25d8fff8a3665b'
        $result.ReceiverCount | Should -Be 900
        $result.TotalReceiverCount | Should -Be 1000
        $result.Percent | Should -Be 90
        $result.SiteCount | Should -Be 2
    }

    It 'groups the classes and the versions of an assembly, without regard to the case of its name' {
        $rows = @(
            (New-Row -Name 'TrendMicro.Agent' -Class 'A' -Receivers 400)
            (New-Row -Name 'trendmicro.agent' -Class 'B' -Receivers 300)
            (New-Row -Name 'Contoso.Intranet' -Token 'aaaa' -Receivers 300)
        )

        $result = Get-Dominance -Row $rows

        $result.ReceiverCount | Should -Be 700
        $result.Percent | Should -Be 70
    }

    It 'says nothing when no assembly has more than half, and exactly half is not more' {
        Get-Dominance -Row @((New-Row -Name 'A' -Token 'a' -Receivers 500), (New-Row -Name 'B' -Token 'b' -Receivers 500)) | Should -BeNullOrEmpty
        Get-Dominance -Row @((New-Row -Name 'A' -Token 'a' -Receivers 400), (New-Row -Name 'B' -Token 'b' -Receivers 300), (New-Row -Name 'C' -Token 'c' -Receivers 300)) | Should -BeNullOrEmpty
    }

    It 'says nothing when there are fewer receivers than the minimum, 100 by default, and gives the result at the minimum' {
        Get-Dominance -Row @((New-Row -Receivers 99)) | Should -BeNullOrEmpty
        (Get-Dominance -Row @((New-Row -Receivers 100))).ReceiverCount | Should -Be 100
        Get-Dominance -Row @((New-Row -Receivers 10)) -Minimum 11 | Should -BeNullOrEmpty
        (Get-Dominance -Row @((New-Row -Receivers 10)) -Minimum 10).ReceiverCount | Should -Be 10
    }

    It 'says nothing for an assembly that the operator ignores, and counts its receivers in the total for the others' {
        $rows = @(
            (New-Row -Receivers 900 -Ignored $true)
            (New-Row -Name 'Contoso.Intranet' -Token '0123456789abcdef' -Receivers 150)
        )

        Get-Dominance -Row $rows | Should -BeNullOrEmpty
    }

    It 'says nothing for an assembly that is not the largest once the ignored receivers are in the total' {
        $rows = @(
            (New-Row -Name 'TrendMicro.Agent' -Receivers 900 -Ignored $true)
            (New-Row -Name 'Contoso.Intranet' -Token '0123456789abcdef' -Receivers 600)
            (New-Row -Name 'Fabrikam.Docs' -Token 'bbbb' -Receivers 500)
        )

        Get-Dominance -Row $rows | Should -BeNullOrEmpty
    }

    It 'gives the share of the receivers that are not ignored when an assembly is ignored only in part' {
        $rows = @(
            (New-Row -Name 'Contoso.Agent' -Class 'Ignored' -Receivers 100 -Ignored $true)
            (New-Row -Name 'Contoso.Agent' -Class 'Counted' -Receivers 700)
            (New-Row -Name 'Fabrikam.Docs' -Token 'bbbb' -Receivers 200)
        )

        $result = Get-Dominance -Row $rows

        $result.AssemblyName | Should -Be 'Contoso.Agent'
        $result.ReceiverCount | Should -Be 700
        $result.TotalReceiverCount | Should -Be 1000
    }

    It 'says nothing when there is no row, a null row or a row of an older version that has no Ignored column' {
        Get-Dominance -Row @() | Should -BeNullOrEmpty
        Get-Dominance -Row @($null) | Should -BeNullOrEmpty
        $old = New-Row -Receivers 500
        $old.PSObject.Properties.Remove('Ignored')
        (Get-Dominance -Row @($old)).ReceiverCount | Should -Be 500
    }

    It 'reads the totals by assembly that the assessment gives, which have no class and no full name' {
        $total = @(
            [PSCustomObject]@{ SiteUrl = 'https://intranet/sites/a'; AssemblyName = 'TrendMicro.Agent'; PublicKeyToken = 'aaaa'; ReceiverCount = 1000; Ignored = $false }
            [PSCustomObject]@{ SiteUrl = 'https://intranet/sites/a'; AssemblyName = 'Contoso.Intranet'; PublicKeyToken = 'bbbb'; ReceiverCount = 205; Ignored = $false }
            [PSCustomObject]@{ SiteUrl = 'https://intranet/sites/b'; AssemblyName = 'TrendMicro.Agent'; PublicKeyToken = 'aaaa'; ReceiverCount = 500; Ignored = $false }
        )

        $result = Get-Dominance -Row $total

        $result.AssemblyName | Should -Be 'TrendMicro.Agent'
        $result.ReceiverCount | Should -Be 1500
        $result.TotalReceiverCount | Should -Be 1705
        $result.Percent | Should -Be 88
        $result.SiteCount | Should -Be 2
    }
}

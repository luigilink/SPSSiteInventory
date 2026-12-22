# ScanProfile reaches the report pack, the manifest counts the site collections that were read with the light profile, and the HTML
# report says it. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function New-Site {
        param ([string]$Name, $Profile, [double]$SizeGB = 1, [string]$NotCollected = '')
        [PSCustomObject]([ordered]@{
                InventoryScope = 'SiteCollection'; Url = "https://intranet/sites/$Name"; Title = $Name; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'
                AssessmentStatus = 'Complete'; Category = 1; CategoryName = 'Simple'; Score = 0; Wave = 1; WaveName = 'Quick wins'
                SizeGB = $SizeGB; Template = 'STS#0'; Reasons = ''; ScanProfile = $Profile; NotCollectedSignals = $NotCollected
            })
    }
}

Describe 'Export-SPSInventoryReport and the light profile' {
    It 'writes ScanProfile in the CSV and the JSON, and counts the light site collections in the manifest' {
        $sites = @((New-Site -Name 'big' -Profile 'Light' -SizeGB 900 -NotCollected 'FileVersionCount'), (New-Site -Name 'small' -Profile 'Full'), (New-Site -Name 'down' -Profile ''))

        $output = Export-SPSInventoryReport -InputObject $sites -OutputFolder (Join-Path $TestDrive 'a') -BaseName 'Ls'

        $csv = @(Import-Csv -Path $output.CsvPath)
        $csv.ScanProfile | Should -Be @('Light', 'Full', '')
        $json = Get-Content -Path $output.JsonPath -Raw | ConvertFrom-Json
        @($json).ScanProfile | Should -Be @('Light', 'Full', '')
        (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Summary.LightScanSiteCount | Should -Be 1
    }

    It 'counts 0 in the manifest when no site collection was read with the light profile, also for records that have no column' {
        $old = New-Site -Name 'old' -Profile 'Full'
        $old.PSObject.Properties.Remove('ScanProfile')

        $output = Export-SPSInventoryReport -InputObject @($old, (New-Site -Name 'full' -Profile 'Full')) -OutputFolder (Join-Path $TestDrive 'b') -BaseName 'Ls'

        (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Summary.LightScanSiteCount | Should -Be 0
    }

    It 'does not count a web application row' {
        $webApplication = [PSCustomObject]@{ InventoryScope = 'WebApplication'; Url = 'https://intranet'; WebApp = 'Intranet'; ScanProfile = 'Light'; AssessmentStatus = 'Failed' }

        $output = Export-SPSInventoryReport -InputObject @((New-Site -Name 'big' -Profile 'Light'), $webApplication) -OutputFolder (Join-Path $TestDrive 'c') -BaseName 'Ls'

        (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Summary.LightScanSiteCount | Should -Be 1
    }
}

Describe 'ConvertTo-SPSInventoryHtml and the light profile' {
    It 'says how many site collections were read with the light profile, the content that they hold and its share' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -Profile 'Light' -SizeGB 900 -NotCollected 'FileVersionCount')
            (New-Site -Name 'b' -Profile 'Light' -SizeGB 300 -NotCollected 'FileVersionCount')
            (New-Site -Name 'c' -Profile 'Full' -SizeGB 100)
        )

        $html | Should -Match '<strong>2</strong> site collection\(s\) were read with the light profile \(LightScan in the settings\), because of their size: they hold <strong>1200 GB</strong> \(92\.3% of the content\)'
        $html | Should -Match 'Raise AboveSizeGB, or remove the collector from LightScan\.Exclude'
    }

    It 'says nothing when no site collection was read with the light profile, whether the column is empty or missing' {
        $old = New-Site -Name 'old' -Profile 'Full'
        $old.PSObject.Properties.Remove('ScanProfile')

        $html = ConvertTo-SPSInventoryHtml -InputObject @($old, (New-Site -Name 'full' -Profile 'Full'), (New-Site -Name 'down' -Profile ''))

        $html | Should -Not -Match 'light profile'
    }

    It 'shows the scan profile in the detail of the site collection that was read with it, and in no other' {
        $light = ConvertTo-SPSInventoryHtml -InputObject @((New-Site -Name 'big' -Profile 'Light' -SizeGB 900 -NotCollected 'FileVersionCount'))
        $full = ConvertTo-SPSInventoryHtml -InputObject @((New-Site -Name 'small' -Profile 'Full'))

        $light | Should -Match 'Scan profile'
        $full | Should -Not -Match 'Scan profile'
    }

    It 'says where to collect a signal that was skipped: Collectors.Exclude or LightScan.Exclude' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @((New-Site -Name 'big' -Profile 'Light' -SizeGB 900 -NotCollected 'FileVersionCount'))

        $html | Should -Match 'Remove the signal from Collectors\.Exclude \(or from LightScan\.Exclude\) in the settings to collect it\.'
    }
}

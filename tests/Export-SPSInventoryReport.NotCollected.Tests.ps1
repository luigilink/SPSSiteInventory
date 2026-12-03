# NotCollectedSignals reaches the report pack, and the HTML report says that signals were not collected. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function New-Site {
        param ([string]$Name, [string]$NotCollected, $FileVersionCount)
        [PSCustomObject]@{
            InventoryScope = 'SiteCollection'; Url = "https://intranet/sites/$Name"; Title = $Name; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'
            AssessmentStatus = 'Complete'; Category = 1; CategoryName = 'Simple'; Score = 0; Wave = 1; WaveName = 'Quick wins'
            SizeGB = 1; Template = 'STS#0'; Reasons = ''; FileVersionCount = $FileVersionCount; NotCollectedSignals = $NotCollected
        }
    }
}

Describe 'Export-SPSInventoryReport and the signals that were not collected' {
    It 'writes the column, and an empty count and not 0 for the signal, in the CSV, the JSON and the datasets that hold a skippable signal' {
        $sites = @((New-Site -Name 'finance' -NotCollected 'FileVersionCount' -FileVersionCount $null), (New-Site -Name 'hr' -NotCollected '' -FileVersionCount 0))

        $output = Export-SPSInventoryReport -InputObject $sites -OutputFolder (Join-Path $TestDrive 'a') -BaseName 'Nc'

        $csv = @(Import-Csv -Path $output.CsvPath)
        $csv[0].NotCollectedSignals | Should -Be 'FileVersionCount'
        $csv[0].FileVersionCount | Should -Be ''
        $csv[1].NotCollectedSignals | Should -Be ''
        $csv[1].FileVersionCount | Should -Be '0'
        foreach ($path in @($output.JsonPath, $output.SitesJsonPath, $output.PermissionsJsonPath, $output.LargeContentJsonPath, $output.CollaborationJsonPath)) {
            $rows = Get-Content -Path $path -Raw | ConvertFrom-Json
            $rows[0].NotCollectedSignals | Should -Be 'FileVersionCount' -Because $path
            $rows[1].NotCollectedSignals | Should -Be '' -Because $path
        }
        $large = Get-Content -Path $output.LargeContentJsonPath -Raw | ConvertFrom-Json
        $large[0].FileVersionCount | Should -BeNullOrEmpty
        $large[1].FileVersionCount | Should -Be 0
    }
}

Describe 'ConvertTo-SPSInventoryHtml and the signals that were not collected' {
    It 'says how many site collections did not collect which signals, and encodes the names' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected 'FileVersionCount; CheckedOutFileCount' -FileVersionCount $null)
            (New-Site -Name 'b' -NotCollected 'FileVersionCount' -FileVersionCount $null)
            (New-Site -Name 'c' -NotCollected '' -FileVersionCount 0)
            (New-Site -Name 'd' -NotCollected 'X<b>' -FileVersionCount 0)
        )

        $html | Should -Match '<strong>3</strong> site collection\(s\) did not collect some signals \(shown as &quot;Not collected&quot; in the detail of the site collection and empty in the CSV and JSON files\): FileVersionCount \(2\), CheckedOutFileCount \(1\), X&lt;b&gt; \(1\)\. A signal that was not collected is not a 0'
    }

    It 'says nothing when every signal was collected, whether the column is empty or missing' {
        $record = New-Site -Name 'a' -NotCollected '' -FileVersionCount 0
        $old = New-Site -Name 'old' -NotCollected '' -FileVersionCount 0
        $old.PSObject.Properties.Remove('NotCollectedSignals')

        ConvertTo-SPSInventoryHtml -InputObject @($record, $old) | Should -Not -Match 'did not collect some signals'
    }
}

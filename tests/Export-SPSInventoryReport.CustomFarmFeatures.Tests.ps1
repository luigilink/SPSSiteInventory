# Tests for the custom farm feature files of Export-SPSInventoryReport: the CSV and JSON files, the manifest, what it returns and the HTML section.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    # Windows PowerShell 5.1 does not unroll a JSON array in a pipeline, so the rows are read with foreach.
    function Read-JsonRow {
        param ([string]$Path)
        $rows = [System.Collections.Generic.List[object]]::new()
        foreach ($row in (Get-Content -Path $Path -Raw | ConvertFrom-Json)) { $rows.Add($row) }
        return $rows.ToArray()
    }

    function New-Row {
        param (
            [string]$Site = 'https://intranet/sites/team', [string]$Id = '11111111-1111-1111-1111-111111111111', [string]$Name = 'Contoso.HomePage', [string]$Title = 'Contoso home page',
            [string]$Scope = 'Web', [string]$Solution = 'contoso.intranet.wsp', [bool]$FullTrust = $false, [int]$Count = 12, [string]$Web = 'https://intranet/sites/team'
        )
        [PSCustomObject]@{
            SiteUrl = $Site; FeatureId = $Id; FeatureName = $Name; FeatureTitle = $Title; Scope = $Scope; SolutionName = $Solution
            IsFullTrust = $FullTrust; ActivationCount = $Count; FirstWebUrl = $Web
        }
    }

    $script:Site = [PSCustomObject]@{
        InventoryScope = 'SiteCollection'; Url = 'https://intranet/sites/team'; Title = 'Team'; WebApp = 'Intranet'
        AssessmentStatus = 'Complete'; Category = 1; CategoryName = 'Simple'; Wave = 1; WaveName = 'Quick wins'; Score = 0; Reasons = ''
        UsesCustomFarmFeature = $true
    }
    $script:Columns = 'SiteUrl,FeatureId,FeatureName,FeatureTitle,Scope,SolutionName,IsFullTrust,ActivationCount,FirstWebUrl'
}

Describe 'Export-SPSInventoryReport custom farm features' {
    It 'puts the new parameter after the ones that it already had, because none has a position and they are positional in the order of declaration' {
        $common = @('Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction', 'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable', 'WhatIf', 'Confirm')
        $name = @((Get-Command -Name Export-SPSInventoryReport).Parameters.Keys | Where-Object { $common -notcontains $_ })
        $before = @(
            'InputObject', 'OutputFolder', 'BaseName', 'EnvName', 'SolutionMap', 'ContentTypes', 'ManagedMetadataLists', 'ExternalLists', 'SharePointAlerts',
            'BcsApplications', 'BcsInventoryComplete', 'SecureStoreApplications', 'SecureStoreInventoryComplete', 'ProfilePropertyMappings', 'ProfileInventoryComplete',
            'SolutionJsonPath', 'ExcludedPersonalSiteCount', 'ExcludedSiteMasterCount', 'HtmlSplitThreshold', 'HtmlRowsPerPage', 'TargetMode', 'SolutionPackages',
            'EventReceiverClasses', 'WorkflowAssociations', 'Timing'
        )

        @($name[0..($before.Count - 1)]) | Should -BeExactly $before
        $name[$before.Count] | Should -BeExactly 'CustomFarmFeatures'
    }

    It 'writes the CSV and the JSON file in the output folder, with the base name and the time stamp of the run, and returns their paths' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -CustomFarmFeatures @((New-Row)) -OutputFolder (Join-Path $TestDrive 'a') -BaseName 'Feat'

        foreach ($path in @($output.CustomFarmFeaturesCsvPath, $output.CustomFarmFeaturesJsonPath)) {
            $path | Should -Exist
            (Split-Path -Path $path -Parent) | Should -Be (Join-Path $TestDrive 'a')
        }
        $stamp = (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Timestamp
        (Split-Path -Path $output.CustomFarmFeaturesCsvPath -Leaf) | Should -Be ('Feat-custom-farm-features-{0}.csv' -f $stamp)
        (Split-Path -Path $output.CustomFarmFeaturesJsonPath -Leaf) | Should -Be ('Feat-custom-farm-features-{0}.json' -f $stamp)
    }

    It 'writes one row for each feature and scope, with the columns of the rows, in the CSV and in the JSON file' {
        $rows = @((New-Row), (New-Row -Id '22222222-2222-2222-2222-222222222222' -Name 'Contoso.Members' -Title '' -Scope 'Site' -Solution 'contoso.members.wsp' -FullTrust $true -Count 1 -Web ''))
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -CustomFarmFeatures $rows -OutputFolder (Join-Path $TestDrive 'b') -BaseName 'Cols'

        (Get-Content -Path $output.CustomFarmFeaturesCsvPath -TotalCount 1) | Should -BeExactly ('"' + ($script:Columns -split ',' -join '","') + '"')
        $csv = @(Import-Csv -Path $output.CustomFarmFeaturesCsvPath)
        $csv | Should -HaveCount 2
        $csv[0].SiteUrl | Should -Be 'https://intranet/sites/team'
        $csv[0].FeatureTitle | Should -Be 'Contoso home page'
        $csv[0].Scope | Should -Be 'Web'
        $csv[0].ActivationCount | Should -Be '12'
        $csv[0].IsFullTrust | Should -BeExactly 'False'
        $csv[1].SolutionName | Should -Be 'contoso.members.wsp'
        $csv[1].IsFullTrust | Should -BeExactly 'True'
        $csv[1].FirstWebUrl | Should -BeExactly ''
        $json = @(Read-JsonRow -Path $output.CustomFarmFeaturesJsonPath)
        $json | Should -HaveCount 2
        $json[0].FeatureName | Should -Be 'Contoso.HomePage'
        $json[0].ActivationCount | Should -Be 12
        $json[1].IsFullTrust | Should -BeTrue
    }

    It 'writes a valid empty report, with the columns, when the parameter is given with no row' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -CustomFarmFeatures @() -OutputFolder (Join-Path $TestDrive 'c') -BaseName 'Empty'

        (Get-Content -Path $output.CustomFarmFeaturesCsvPath -Raw).Trim() | Should -BeExactly ('"' + ($script:Columns -split ',' -join '","') + '"')
        @(Read-JsonRow -Path $output.CustomFarmFeaturesJsonPath) | Should -HaveCount 0
    }

    It 'lists the files in the manifest, without changing its version' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -CustomFarmFeatures @((New-Row)) -OutputFolder (Join-Path $TestDrive 'd') -BaseName 'Manifest'

        $manifest = Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json

        $manifest.Files.CustomFarmFeaturesCsv | Should -Be $output.CustomFarmFeaturesCsvPath
        $manifest.Files.CustomFarmFeaturesJson | Should -Be $output.CustomFarmFeaturesJsonPath
        $manifest.ReportPackVersion | Should -Be '1.0'
    }

    It 'writes no file, and lists none, when the parameter is not given' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -OutputFolder (Join-Path $TestDrive 'e') -BaseName 'None'

        $output.CustomFarmFeaturesCsvPath | Should -BeNullOrEmpty
        $output.CustomFarmFeaturesJsonPath | Should -BeNullOrEmpty
        @(Get-ChildItem -Path (Join-Path $TestDrive 'e') -Filter '*custom-farm-features*') | Should -HaveCount 0
        $manifest = Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json
        $manifest.Files.CustomFarmFeaturesCsv | Should -BeNullOrEmpty
        $manifest.Files.CustomFarmFeaturesJson | Should -BeNullOrEmpty
    }

    It 'neutralizes a cell that a spreadsheet could read as a formula, as the title of a feature that SharePoint gives' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -CustomFarmFeatures @((New-Row -Title '=HYPERLINK("http://example.invalid")')) -OutputFolder (Join-Path $TestDrive 'f') -BaseName 'Formula'

        @(Import-Csv -Path $output.CustomFarmFeaturesCsvPath)[0].FeatureTitle | Should -Be '''=HYPERLINK("http://example.invalid")'
    }

    It 'adds the Custom farm features section to the HTML report when there is a row, and not otherwise' {
        $with = Export-SPSInventoryReport -InputObject @($script:Site) -CustomFarmFeatures @((New-Row)) -OutputFolder (Join-Path $TestDrive 'g') -BaseName 'With'
        $without = Export-SPSInventoryReport -InputObject @($script:Site) -CustomFarmFeatures @() -OutputFolder (Join-Path $TestDrive 'h') -BaseName 'Without'
        $absent = Export-SPSInventoryReport -InputObject @($script:Site) -OutputFolder (Join-Path $TestDrive 'i') -BaseName 'Absent'

        (Get-Content -Path $with.HtmlPath -Raw) | Should -Match '<h2 id="custom-farm-features">Custom farm features</h2>'
        (Get-Content -Path $without.HtmlPath -Raw) | Should -Not -Match 'custom-farm-features'
        (Get-Content -Path $absent.HtmlPath -Raw) | Should -Not -Match 'custom-farm-features'
    }

    It 'does not touch the files of the other datasets, which are the same with or without the rows' {
        $without = Export-SPSInventoryReport -InputObject @($script:Site) -OutputFolder (Join-Path $TestDrive 'j') -BaseName 'Same'
        $with = Export-SPSInventoryReport -InputObject @($script:Site) -CustomFarmFeatures @((New-Row)) -OutputFolder (Join-Path $TestDrive 'k') -BaseName 'Same'

        (Get-Content -Path $with.CsvPath -Raw) | Should -Be (Get-Content -Path $without.CsvPath -Raw)
        (Get-Content -Path $with.SitesJsonPath -Raw) | Should -Be (Get-Content -Path $without.SitesJsonPath -Raw)
    }

    It 'gives the new columns of the record to the inventory CSV and JSON files, which keep every field of the record' {
        $site = $script:Site.PSObject.Copy()
        $site | Add-Member -NotePropertyName CustomFarmFeatureCount -NotePropertyValue 3
        $site | Add-Member -NotePropertyName CustomFarmFeatureSolutions -NotePropertyValue 'contoso.intranet.wsp; contoso.members.wsp'
        $site | Add-Member -NotePropertyName CustomFarmFeatureExamples -NotePropertyValue 'Contoso home page (Web scope, 12 web(s), solution contoso.intranet.wsp)'

        $output = Export-SPSInventoryReport -InputObject @($site) -OutputFolder (Join-Path $TestDrive 'l') -BaseName 'Record'

        $csv = @(Import-Csv -Path $output.CsvPath)
        $csv[0].CustomFarmFeatureCount | Should -Be '3'
        $csv[0].CustomFarmFeatureSolutions | Should -Be 'contoso.intranet.wsp; contoso.members.wsp'
        $json = @(Read-JsonRow -Path $output.JsonPath)
        $json[0].CustomFarmFeatureExamples | Should -Match 'Contoso home page'
    }
}

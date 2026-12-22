# Tests for the web files of Export-SPSInventoryReport: the CSV and JSON files, the manifest, what it returns, and the HTML report, which stays as it is.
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
            [string]$Url = 'https://intranet/sites/team', [string]$Title = 'Team', [int]$Depth = 0, [string]$Relative = '', [string]$Parent = '',
            [string]$Template = 'STS#0', [object]$ListCount = 4, [string]$Warning = ''
        )
        [PSCustomObject]@{
            SiteUrl = 'https://intranet/sites/team'; WebUrl = $Url; Title = $Title; RelativeUrl = $Relative; Depth = $Depth; ParentWebUrl = $Parent
            IsAppWeb = $false; Template = $Template; TemplateLanguageLcid = 1033; TemplateLanguageTag = 'en-US'; HasUniquePermissions = ($Depth -eq 0)
            LastModified = '2026-03-04 05:06:07'; ListCount = $ListCount; LibraryCount = 2; CustomFarmFeatureCount = 1
            CustomFarmFeatureSolutions = 'contoso.intranet.wsp'; CustomFarmFeatureNames = 'Contoso home page (contoso.intranet.wsp)'
            ScanSeconds = 0.04; WebInventoryComplete = ($Warning -eq ''); WebInventoryWarnings = $Warning
        }
    }

    $script:Site = [PSCustomObject]@{
        InventoryScope = 'SiteCollection'; Url = 'https://intranet/sites/team'; Title = 'Team'; WebApp = 'Intranet'
        AssessmentStatus = 'Complete'; Category = 1; CategoryName = 'Simple'; Wave = 1; WaveName = 'Quick wins'; Score = 0; Reasons = ''
    }
    $script:Columns = @(
        'SiteUrl', 'WebUrl', 'Title', 'RelativeUrl', 'Depth', 'ParentWebUrl', 'IsAppWeb', 'Template', 'TemplateLanguageLcid', 'TemplateLanguageTag',
        'HasUniquePermissions', 'LastModified', 'ListCount', 'LibraryCount', 'CustomFarmFeatureCount', 'CustomFarmFeatureSolutions',
        'CustomFarmFeatureNames', 'ScanSeconds', 'WebInventoryComplete', 'WebInventoryWarnings'
    )
}

Describe 'Export-SPSInventoryReport web report' {
    It 'puts the new parameter after the ones that it already had, because none has a position and they are positional in the order of declaration' {
        $common = @('Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction', 'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable', 'WhatIf', 'Confirm')
        $name = @((Get-Command -Name Export-SPSInventoryReport).Parameters.Keys | Where-Object { $common -notcontains $_ })

        $name[-1] | Should -BeExactly 'Webs'
        $name[-2] | Should -BeExactly 'CustomFarmFeatures'
    }

    It 'writes the CSV and the JSON file in the output folder, with the base name and the time stamp of the run, and returns their paths' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs @((New-Row)) -OutputFolder (Join-Path $TestDrive 'a') -BaseName 'Web'

        foreach ($path in @($output.WebsCsvPath, $output.WebsJsonPath)) {
            $path | Should -Exist
            (Split-Path -Path $path -Parent) | Should -Be (Join-Path $TestDrive 'a')
        }
        $stamp = (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Timestamp
        (Split-Path -Path $output.WebsCsvPath -Leaf) | Should -Be ('Web-webs-{0}.csv' -f $stamp)
        (Split-Path -Path $output.WebsJsonPath -Leaf) | Should -Be ('Web-webs-{0}.json' -f $stamp)
    }

    It 'writes one row for each web, with the columns of the report, in the CSV and in the JSON file' {
        $rows = @(
            (New-Row)
            (New-Row -Url 'https://intranet/sites/team/hr' -Title 'HR' -Depth 1 -Relative 'hr' -Parent 'https://intranet/sites/team')
        )
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs $rows -OutputFolder (Join-Path $TestDrive 'b') -BaseName 'Cols'

        (Get-Content -Path $output.WebsCsvPath -TotalCount 1) | Should -BeExactly ('"' + ($script:Columns -join '","') + '"')
        $csv = @(Import-Csv -Path $output.WebsCsvPath)
        $csv | Should -HaveCount 2
        $csv[0].WebUrl | Should -Be 'https://intranet/sites/team'
        $csv[0].Depth | Should -Be '0'
        $csv[0].ParentWebUrl | Should -BeExactly ''
        $csv[1].Title | Should -Be 'HR'
        $csv[1].RelativeUrl | Should -Be 'hr'
        $csv[1].ParentWebUrl | Should -Be 'https://intranet/sites/team'
        $csv[1].HasUniquePermissions | Should -BeExactly 'False'
        $csv[1].ListCount | Should -Be '4'
        $json = @(Read-JsonRow -Path $output.WebsJsonPath)
        $json | Should -HaveCount 2
        $json[1].WebUrl | Should -Be 'https://intranet/sites/team/hr'
        $json[1].Depth | Should -Be 1
        $json[1].ParentWebUrl | Should -Be 'https://intranet/sites/team'
        $json[0].WebInventoryComplete | Should -BeTrue
        $json[0].ScanSeconds | Should -Be 0.04
    }

    It 'has the columns of the rows of Get-SPSWebInventory, in the same order, so that a column that the collector adds is not left out of the files' {
        Mock Add-SPSInventoryEvent -ModuleName SPSSiteInventory.Common { }
        $web = [PSCustomObject]@{
            Url = 'https://intranet/sites/team'; Title = 'Team'; WebTemplate = 'STS'; Configuration = '0'; Language = 1033
            HasUniqueRoleAssignments = $true; LastItemModifiedDate = [datetime]'2026-03-04T05:06:07'; Lists = @(); Features = @()
        }
        $web | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
        $site = [PSCustomObject]@{ Url = 'https://intranet/sites/team'; AllWebs = @($web) }

        $collected = @(Get-SPSWebInventory -Site $site)

        @($collected[0].PSObject.Properties.Name) | Should -Be $script:Columns
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs $collected -OutputFolder (Join-Path $TestDrive 'contract') -BaseName 'Contract'
        @((Import-Csv -Path $output.WebsCsvPath)[0].PSObject.Properties.Name) | Should -Be $script:Columns
    }

    It 'leaves a value that could not be read empty in the CSV and null in the JSON, which is not 0 and not False' {
        $row = New-Row -ListCount $null
        $row.HasUniquePermissions = $null
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs @($row) -OutputFolder (Join-Path $TestDrive 'null') -BaseName 'Null'

        $csv = @(Import-Csv -Path $output.WebsCsvPath)
        $csv[0].ListCount | Should -BeExactly ''
        $csv[0].HasUniquePermissions | Should -BeExactly ''
        $json = @(Read-JsonRow -Path $output.WebsJsonPath)
        $json[0].ListCount | Should -BeNullOrEmpty
        $json[0].HasUniquePermissions | Should -BeNullOrEmpty
    }

    It 'writes the row of a site collection whose webs could not be listed with the same columns, empty cells in the CSV file and null values in the JSON file' {
        $failure = & (Get-Module -Name SPSSiteInventory.Common) { Get-SPSWebFailureRow -SiteUrl 'https://intranet/sites/locked' -Message 'Access to this Web site has been blocked.' -Seconds 0.2 }
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs @((New-Row), $failure) -OutputFolder (Join-Path $TestDrive 'failure') -BaseName 'Failure'

        $csv = @(Import-Csv -Path $output.WebsCsvPath)
        $csv | Should -HaveCount 2
        @($csv[1].PSObject.Properties.Name) | Should -Be $script:Columns
        $csv[1].WebUrl | Should -Be 'https://intranet/sites/locked'
        $csv[1].Depth | Should -Be '0'
        $csv[1].ListCount | Should -BeExactly ''
        $csv[1].WebInventoryComplete | Should -BeExactly 'False'
        $csv[1].WebInventoryWarnings | Should -Be 'The webs of the site collection could not be listed: Access to this Web site has been blocked.'
        $json = @(Read-JsonRow -Path $output.WebsJsonPath)
        $json[1].ListCount | Should -BeNullOrEmpty
        $json[1].HasUniquePermissions | Should -BeNullOrEmpty
        $json[1].WebInventoryComplete | Should -BeFalse
    }

    It 'writes a valid empty report, with the columns, when the parameter is given with no row' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs @() -OutputFolder (Join-Path $TestDrive 'c') -BaseName 'Empty'

        (Get-Content -Path $output.WebsCsvPath -Raw).Trim() | Should -BeExactly ('"' + ($script:Columns -join '","') + '"')
        @(Read-JsonRow -Path $output.WebsJsonPath) | Should -HaveCount 0
    }

    It 'lists the files in the manifest and counts the webs, without changing its version' {
        $rows = @((New-Row), (New-Row -Url 'https://intranet/sites/team/hr' -Depth 1), (New-Row -Url 'https://intranet/sites/team/it' -Depth 1))
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs $rows -OutputFolder (Join-Path $TestDrive 'd') -BaseName 'Manifest'

        $manifest = Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json

        $manifest.Files.WebsCsv | Should -Be $output.WebsCsvPath
        $manifest.Files.WebsJson | Should -Be $output.WebsJsonPath
        $manifest.Summary.WebCount | Should -Be 3
        $manifest.ReportPackVersion | Should -Be '1.0'
    }

    It 'counts 0 webs in the manifest for an empty report, which is not the null of a scan without the report' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs @() -OutputFolder (Join-Path $TestDrive 'd0') -BaseName 'Zero'

        $manifest = Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json

        $manifest.Summary.WebCount | Should -Be 0
        $manifest.Summary.WebCount | Should -Not -BeNullOrEmpty
    }

    It 'writes no file, lists none and counts no web when the parameter is not given' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -OutputFolder (Join-Path $TestDrive 'e') -BaseName 'None'

        $output.WebsCsvPath | Should -BeNullOrEmpty
        $output.WebsJsonPath | Should -BeNullOrEmpty
        @(Get-ChildItem -Path (Join-Path $TestDrive 'e') -Filter '*-webs-*') | Should -HaveCount 0
        $manifest = Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json
        $manifest.Files.WebsCsv | Should -BeNullOrEmpty
        $manifest.Files.WebsJson | Should -BeNullOrEmpty
        $manifest.Summary.WebCount | Should -BeNullOrEmpty
    }

    It 'neutralizes a cell that a spreadsheet could read as a formula, as the title of a web that a user typed' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs @((New-Row -Title '=HYPERLINK("http://example.invalid")')) -OutputFolder (Join-Path $TestDrive 'f') -BaseName 'Formula'

        @(Import-Csv -Path $output.WebsCsvPath)[0].Title | Should -Be '''=HYPERLINK("http://example.invalid")'
        @(Read-JsonRow -Path $output.WebsJsonPath)[0].Title | Should -Be '=HYPERLINK("http://example.invalid")'
    }

    It 'keeps the webs out of the HTML report, which stays light' {
        $output = Export-SPSInventoryReport -InputObject @($script:Site) -Webs @((New-Row -Url 'https://intranet/sites/team/payroll-2026-unique-marker' -Depth 1)) -OutputFolder (Join-Path $TestDrive 'g') -BaseName 'Html'

        (Get-Content -Path $output.HtmlPath -Raw) | Should -Not -Match 'payroll-2026-unique-marker'
    }

    It 'does not touch the files of the other datasets, which are the same with or without the rows' {
        $without = Export-SPSInventoryReport -InputObject @($script:Site) -OutputFolder (Join-Path $TestDrive 'j') -BaseName 'Same'
        $with = Export-SPSInventoryReport -InputObject @($script:Site) -Webs @((New-Row)) -OutputFolder (Join-Path $TestDrive 'k') -BaseName 'Same'

        (Get-Content -Path $with.CsvPath -Raw) | Should -Be (Get-Content -Path $without.CsvPath -Raw)
        (Get-Content -Path $with.SitesJsonPath -Raw) | Should -Be (Get-Content -Path $without.SitesJsonPath -Raw)
    }
}

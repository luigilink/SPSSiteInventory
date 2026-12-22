# The orchestrator reads SharePoint, so it cannot run here: these tests read its code, and check that the web report is read from the settings, that the
# pass that reads the webs runs only when it is on, after the assessment, with the raw inventory and the catalog of the custom features, that its rows reach
# the export only when it ran, and that the files are logged.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    $script:Path = Join-Path $repoRoot 'src/Invoke-SPSSiteInventory.ps1'
    $script:Text = Get-Content -LiteralPath $script:Path -Raw
    $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:Path, [ref]$null, [ref]$null)
    $script:Commands = @($script:Ast.FindAll({ param ($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))

    function Get-CommandText {
        param ([string]$Name)
        @($script:Commands | Where-Object { $_.GetCommandName() -eq $Name })
    }
}

Describe 'Invoke-SPSSiteInventory.ps1 and the web report' {
    It 'is valid PowerShell' {
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($script:Path, [ref]$null, [ref]$errors)

        $errors | Should -BeNullOrEmpty
    }

    It 'reads the WebReport section of the settings in the module, where the option is validated, and gives nothing when the section is missing' {
        $call = @(Get-CommandText -Name 'Get-SPSWebReportOption')

        $call | Should -HaveCount 1
        $call[0].Extent.Text | Should -Be 'Get-SPSWebReportOption -Settings $WebReportSettings'
        $script:Text | Should -Match '\$webReportSettings = if \(\$settings\.ContainsKey\(''WebReport''\)\) \{\s+\$settings\.WebReport\s+\}\s+else \{\s+@\{\}\s+\}'
        $script:Text | Should -Match '\$webReportOption = & \$commonModule \{\s+param \(\$WebReportSettings\)\s+Get-SPSWebReportOption -Settings \$WebReportSettings\s+\} \$webReportSettings'
    }

    It 'reads the option before the scan starts, so that a wrong setting stops the run before any site collection is read' {
        $script:Text.IndexOf('Get-SPSWebReportOption -Settings') | Should -BeLessThan $script:Text.IndexOf('Import-SPSSharePointCommand')
    }

    It 'says in the log, at the information level, that the report is on, and does not say it otherwise' {
        $event = @($script:Commands | Where-Object { $_.GetCommandName() -eq 'Add-SPSInventoryEvent' -and $_.Extent.Text -match 'WebReport\.Enabled' })

        $event | Should -HaveCount 1
        $event[0].Extent.Text | Should -Match '-Level Information'
        $script:Text | Should -Match 'if \(\$webReportOption\.Enabled\) \{\s+Add-SPSInventoryEvent -Message ''Web report \(WebReport\.Enabled\)'
    }

    It 'runs the pass that reads the webs once, in the module, only when the report is on, as a phase of its own' {
        $call = @(Get-CommandText -Name 'Invoke-SPSWebReport')

        $call | Should -HaveCount 1
        $call[0].Extent.Text | Should -Be 'Invoke-SPSWebReport -Inventory $Inventory -CustomFeatureId $CustomFeatureId -FullTrustFeatureId $FullTrustFeatureId -CustomFeatureCatalog $CustomFeatureCatalog'
        $script:Text | Should -Match '\$webReport = \$null\s+if \(\$webReportOption\.Enabled\) \{\s+\$webReport = & \$commonModule \{\s+param \(\$Inventory, \$CustomFeatureId, \$FullTrustFeatureId, \$CustomFeatureCatalog\)'
        $script:Text | Should -Match '\} \$inventory \$customFeatureId \$fullTrustFeatureId \$customFeatureCatalog\r?\n\s+& \$endPhase ''Reading the webs'' \(''\{0\} web\(s\) in \{1\} site collection\(s\)'' -f \$webReport\.WebCount, \$webReport\.SiteCollectionCount\)'
    }

    It 'reads the webs of the site collections that were enumerated, and not of the assessed records, which a failed assessment leaves incomplete' {
        $script:Text | Should -Not -Match 'Invoke-SPSWebReport[^\r\n]*\$scored'
        $script:Text | Should -Match '\} \$inventory \$customFeatureId \$fullTrustFeatureId \$customFeatureCatalog'
    }

    It 'reads the webs after the assessment has processed its results, and before the farm-wide definitions and the export' {
        $pass = $script:Text.IndexOf('$webReport = & $commonModule')

        $pass | Should -BeGreaterThan $script:Text.IndexOf('& $endPhase ''Processing the assessment results''')
        $pass | Should -BeLessThan $script:Text.IndexOf('Reading Business Connectivity Services definitions.')
        $pass | Should -BeLessThan $script:Text.IndexOf('$output = Export-SPSInventoryReport')
    }

    It 'gives the rows of the pass to the export through a splat that exists only when the pass ran, so that no empty file is written otherwise' {
        $export = @(Get-CommandText -Name 'Export-SPSInventoryReport')

        $script:Text | Should -Match '\$webExportParams = @\{\}\s+if \(\$null -ne \$webReport\) \{\s+\$webExportParams\[''Webs''\] = @\(\$webReport\.Webs\)'
        $export | Should -HaveCount 1
        $export[0].Extent.Text | Should -Match '@webExportParams -TargetMode \$targetMode -Timing \$scanTiming @packageExportParams$'
        $script:Text.IndexOf('$webExportParams = @{}') | Should -BeLessThan $script:Text.IndexOf('$output = Export-SPSInventoryReport')
        $script:Text.IndexOf('$webExportParams = @{}') | Should -BeGreaterThan $script:Text.IndexOf('$webReport = & $commonModule')
    }

    It 'logs the paths of the web report, once, at the information level, only when the pass ran' {
        $event = @($script:Commands | Where-Object { $_.GetCommandName() -eq 'Add-SPSInventoryEvent' -and $_.Extent.Text -match 'Web report\.' })

        $event | Should -HaveCount 1
        $event[0].Extent.Text | Should -Match 'CSV: \$\(\$output\.WebsCsvPath\) \| JSON: \$\(\$output\.WebsJsonPath\)'
        $event[0].Extent.Text | Should -Match '-Level Information'
        $script:Text | Should -Match 'if \(\$null -ne \$webReport\) \{\s+Add-SPSInventoryEvent -Message "Web report\. CSV:'
    }
}

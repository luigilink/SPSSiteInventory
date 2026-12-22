# The orchestrator reads SharePoint, so it cannot run here: these tests read its code, and check that the catalog of the features of the custom
# farm solutions is built once, in the module, from the farm map and the inspected packages, that it reaches the assessment, that the feature rows of
# the assessment reach the export, and that the files are logged.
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

Describe 'Invoke-SPSSiteInventory.ps1 and the custom farm features' {
    It 'is valid PowerShell' {
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($script:Path, [ref]$null, [ref]$errors)

        $errors | Should -BeNullOrEmpty
    }

    It 'builds the catalog of the features of the custom solutions once, in the module, from the farm map and the inspected packages' {
        $call = @(Get-CommandText -Name 'Get-SPSCustomFeatureCatalog')

        $call | Should -HaveCount 1
        $call[0].Extent.Text | Should -Be 'Get-SPSCustomFeatureCatalog -SolutionMap $SolutionMap -SolutionPackages $SolutionPackage'
        $script:Text | Should -Match '\$customFeatureCatalog = & \$commonModule \{\s+param \(\$SolutionMap, \$SolutionPackage\)\s+Get-SPSCustomFeatureCatalog -SolutionMap \$SolutionMap -SolutionPackages \$SolutionPackage\s+\} @\(\$solutionMap\) \$solutionPackages'
    }

    It 'reads the packages before it builds the catalog, which they fill, and builds it before the assessment that uses it' {
        $catalog = $script:Text.IndexOf('Get-SPSCustomFeatureCatalog -SolutionMap')

        $catalog | Should -BeGreaterThan $script:Text.IndexOf('Get-SPSSolutionPackageInfo @packageParams')
        $catalog | Should -BeLessThan $script:Text.IndexOf('Invoke-SPSiteAssessment -Inventory')
    }

    It 'gives the catalog to the block of the assessment, which gives it to the assessment' {
        $call = @(Get-CommandText -Name 'Invoke-SPSiteAssessment')

        $call | Should -HaveCount 1
        $call[0].Extent.Text | Should -Match '-CustomFeatureCatalog \$CustomFeatureCatalog -LightScan \$LightScan$'
        $script:Text | Should -Match 'param \(\$Inventory, [^)]*\$IgnoredEventReceiverAssembly, \$CustomFeatureCatalog, \$LightScan\)'
        $script:Text | Should -Match '\$eventReceiverOption\.IgnoreAssemblies \$customFeatureCatalog \$lightScanSettings\r?\n'
    }

    It 'gives the custom farm feature rows of the assessment to the export, before the splat of the packages' {
        $export = @(Get-CommandText -Name 'Export-SPSInventoryReport')

        $script:Text | Should -Match '\$customFarmFeatures = @\(\$assessment\.CustomFarmFeatures\)'
        $export | Should -HaveCount 1
        $export[0].Extent.Text | Should -Match '-CustomFarmFeatures \$customFarmFeatures '
        $export[0].Extent.Text.IndexOf('-CustomFarmFeatures') | Should -BeLessThan $export[0].Extent.Text.IndexOf('@packageExportParams')
        $script:Text.IndexOf('$customFarmFeatures = @($assessment.CustomFarmFeatures)') | Should -BeLessThan $script:Text.IndexOf('$output = Export-SPSInventoryReport')
    }

    It 'logs the paths of the custom farm feature report, once, at the information level' {
        $event = @($script:Commands | Where-Object { $_.GetCommandName() -eq 'Add-SPSInventoryEvent' -and $_.Extent.Text -match 'Custom farm feature report\.' })

        $event | Should -HaveCount 1
        $event[0].Extent.Text | Should -Match 'CSV: \$\(\$output\.CustomFarmFeaturesCsvPath\) \| JSON: \$\(\$output\.CustomFarmFeaturesJsonPath\)'
        $event[0].Extent.Text | Should -Match '-Level Information'
    }
}

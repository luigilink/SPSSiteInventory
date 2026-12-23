# The orchestrator reads SharePoint, so it cannot run here: these tests read its code, and check that it reads and validates the
# LightScan section before the scan, says what the light profile skips and what it will apply to, and gives the section to the
# assessment.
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

    # The condition of the if, or of the elseif, that holds the node.
    function Get-EnclosingCondition {
        param ($Node)
        $parent = $Node.Parent
        while ($null -ne $parent) {
            if ($parent -is [System.Management.Automation.Language.IfStatementAst]) {
                foreach ($clause in $parent.Clauses) {
                    if ($clause.Item2.Extent.StartOffset -le $Node.Extent.StartOffset -and $clause.Item2.Extent.EndOffset -ge $Node.Extent.EndOffset) {
                        return $clause.Item1.Extent.Text
                    }
                }
            }
            $parent = $parent.Parent
        }
        return $null
    }
}

Describe 'Invoke-SPSSiteInventory.ps1 and the light profile' {
    It 'is valid PowerShell' {
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($script:Path, [ref]$null, [ref]$errors)

        $errors | Should -BeNullOrEmpty
    }

    It 'reads and validates the LightScan section in the module, before the scan' {
        $option = @(Get-CommandText -Name 'Get-SPSLightScanOption')

        $option | Should -HaveCount 1
        $option[0].Extent.Text | Should -Be 'Get-SPSLightScanOption -Settings $LightScanSettings -Scoring $Scoring'
        $script:Text | Should -Match '\$lightScanSettings = if \(\$settings\.ContainsKey\(''LightScan''\)\) \{\s+\$settings\.LightScan\s+\}\s+else \{\s+@\{\}\s+\}'
        $script:Text.IndexOf('$lightScanOption = & $commonModule') | Should -BeLessThan $script:Text.IndexOf('Import-SPSSharePointCommand')
    }

    It 'says at the information level which collectors the light profile skips, and only when it is on' {
        $event = @($script:Commands | Where-Object { $_.GetCommandName() -eq 'Add-SPSInventoryEvent' -and $_.Extent.Text -match 'Light profile \(LightScan\)' })

        $event | Should -HaveCount 1
        $event[0].Extent.Text | Should -Match '-Level Information'
        (Get-EnclosingCondition -Node $event[0]) | Should -Be '$lightScanOption.Enabled'
    }

    It 'writes the threshold as it is set, so that a small one is not rounded to 0' {
        $assignment = $script:Ast.Find({ param ($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq '$lightScanSize' }, $true)
        $assignment | Should -Not -BeNullOrEmpty
        $format = [scriptblock]::Create($assignment.Right.Extent.Text)

        foreach ($case in @(@{ Size = 0.0005; Text = '0.0005' }, @{ Size = 0.75; Text = '0.75' }, @{ Size = 500; Text = '500' })) {
            $lightScanOption = [PSCustomObject]@{ AboveSizeGB = [System.Double]$case.Size }

            (& $format) | Should -Be $case.Text
        }
    }

    It 'warns for a signal that the light profile skips, that has a weight or blocks, and that Collectors.Exclude does not skip already' {
        $event = @($script:Commands | Where-Object { $_.GetCommandName() -eq 'Add-SPSInventoryEvent' -and $_.Extent.Text -match 'is skipped by LightScan\.Exclude' })

        $event | Should -HaveCount 1
        $event[0].Extent.Text | Should -Match '-Level Warning'
        $script:Text | Should -Match 'foreach \(\$skippedSignal in @\(\$lightScanOption\.ScoredNotCollected \| Where-Object \{ \$collectorOption\.NotCollected -notcontains \$_ \}\)\)'
        (Get-EnclosingCondition -Node $event[0]) | Should -Be '$lightScanOption.Enabled'
    }

    It 'says before the assessment how many site collections reach the size and which share of the content they hold, and only when it is on' {
        $summary = @(Get-CommandText -Name 'Get-SPSLightScanSummary')
        $event = @($script:Commands | Where-Object { $_.GetCommandName() -eq 'Add-SPSInventoryEvent' -and $_.Extent.Text -match 'Light profile: \{0\} of \{1\} site collection\(s\)' })

        $summary | Should -HaveCount 1
        $summary[0].Extent.Text | Should -Be 'Get-SPSLightScanSummary -Inventory $Inventory -Option $Option'
        $event | Should -HaveCount 1
        $event[0].Extent.Text | Should -Match '-Level Information'
        (Get-EnclosingCondition -Node $event[0]) | Should -Be '$lightScanOption.Enabled'
        $script:Text.IndexOf('Get-SPSLightScanSummary') | Should -BeGreaterThan $script:Text.IndexOf('collecting customization signals.')
        $script:Text.IndexOf('Get-SPSLightScanSummary') | Should -BeLessThan $script:Text.IndexOf('$assessment = & $commonModule')
    }

    It 'gives the section to the assessment' {
        $call = @(Get-CommandText -Name 'Invoke-SPSiteAssessment')

        $call | Should -HaveCount 1
        $call[0].Extent.Text | Should -Match '-LightScan \$LightScan$'
        $script:Text | Should -Match '\$eventReceiverOption\.IgnoreAssemblies \$customFeatureCatalog \$lightScanSettings\r?\n'
    }
}

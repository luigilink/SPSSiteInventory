# The two signals of the SharePoint 2013 workflows are named in one place, and the operator cannot skip them: the remedy that the report gives
# for a Workflow Manager that cannot be read (connect it) is never a setting. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common
}

Describe 'Get-SPSWorkflowManagerSignalName' {
    It 'names the count of the subscriptions and the count of the running instances, in the order of the reports' {
        $names = @(& $script:Module { Get-SPSWorkflowManagerSignalName })

        $names | Should -HaveCount 2
        $names[0] | Should -BeExactly 'Workflow2013Count'
        $names[1] | Should -BeExactly 'Workflow2013RunningInstanceCount'
    }

    It 'names signals that Collectors.Exclude rejects, so that the report never says to remove them from the settings' {
        $names = @(& $script:Module { Get-SPSWorkflowManagerSignalName })

        foreach ($name in $names) {
            { & $script:Module { param ($n) Get-SPSCollectorOption -Settings @{ Exclude = @($n) } } $name } | Should -Throw -ExpectedMessage '*not a collector that can be skipped*' -Because $name
        }
    }

    It 'names signals that LightScan.Exclude rejects too' {
        $names = @(& $script:Module { Get-SPSWorkflowManagerSignalName })

        foreach ($name in $names) {
            { & $script:Module { param ($n) Get-SPSLightScanOption -Settings @{ AboveSizeGB = 1; Exclude = @($n) } } $name } | Should -Throw -ExpectedMessage '*not a collector that can be skipped*' -Because $name
        }
    }
}

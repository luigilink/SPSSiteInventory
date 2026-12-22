# Behavior tests for Get-SPSWebReportOption (pure, no farm needed).
BeforeAll {
    $repoRoot   = Split-Path -Path $PSScriptRoot -Parent
    $modulePath = Join-Path -Path $repoRoot -ChildPath 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1'
    Import-Module -Name $modulePath -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Get-Option {
        param ([object]$Settings, [switch]$NoSettings)
        if ($NoSettings) {
            & $script:Module { Get-SPSWebReportOption }
        }
        else {
            & $script:Module { param ($Section) Get-SPSWebReportOption -Settings $Section } $Settings
        }
    }
}

Describe 'Get-SPSWebReportOption' {
    It 'is off by default, when there is no section or an empty one' {
        foreach ($option in @((Get-Option -NoSettings), (Get-Option -Settings $null), (Get-Option -Settings @{}))) {
            $option.Enabled | Should -BeFalse
            $option.Enabled | Should -BeOfType [bool]
        }
    }

    It 'honors an explicit boolean, whatever the case of the key and the kind of dictionary' {
        (Get-Option -Settings @{ Enabled = $true }).Enabled | Should -BeTrue
        (Get-Option -Settings @{ enabled = $true }).Enabled | Should -BeTrue
        (Get-Option -Settings ([ordered]@{ Enabled = $true })).Enabled | Should -BeTrue
        (Get-Option -Settings @{ Enabled = $false }).Enabled | Should -BeFalse
    }

    It 'rejects <Description> instead of coercing it' -ForEach @(
        @{ Description = "the string 'false'"; Value = 'false' }
        @{ Description = "the string 'true'"; Value = 'true' }
        @{ Description = 'the number 1'; Value = 1 }
        @{ Description = 'the number 0'; Value = 0 }
        @{ Description = 'a null value'; Value = $null }
        @{ Description = 'an empty string'; Value = '' }
    ) {
        { Get-Option -Settings @{ Enabled = $Value } } | Should -Throw -ExpectedMessage '*WebReport.Enabled must be $true or $false.*'
    }

    It 'rejects a setting that is not Enabled, naming it, so that a misspelled setting does not leave the report off' {
        { Get-Option -Settings @{ Enable = $true } } | Should -Throw -ExpectedMessage '*WebReport.Enable is not a setting of the WebReport section. The only setting is Enabled*'
        { Get-Option -Settings @{ Enabled = $true; IncludeSize = $true } } | Should -Throw -ExpectedMessage '*WebReport.IncludeSize is not a setting of the WebReport section*'
    }
}

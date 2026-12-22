# The settings loader validates the optional LightScan section before the scan starts. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function New-SettingsFile {
        param ([string]$Name, [string]$Section)
        $path = Join-Path $TestDrive $Name
        @"
@{
    EnvName = 'TEST'
    Scoring = @{
        Weights = @{ EventReceivers = 0.2; Workflow2010Count = 3.0; FileVersionCount = 0.02 }
        Thresholds = @{ Moderate = 1.0; Complex = 6.0 }
        BlockingSignals = @()
    }
    $Section
}
"@ | Set-Content -Path $path -Encoding UTF8
        $path
    }
}

Describe 'Get-SPSInventorySetting and LightScan' {
    It 'loads a file with the section, and gives it as it is written' {
        $path = New-SettingsFile -Name 'light-valid.psd1' -Section "LightScan = @{ AboveSizeGB = 500; Exclude = @('FileVersionCount', 'CheckedOutFileCount') }"

        $settings = Get-SPSInventorySetting -Path $path

        $settings.LightScan.AboveSizeGB | Should -Be 500
        $settings.LightScan.Exclude | Should -Be @('FileVersionCount', 'CheckedOutFileCount')
    }

    It 'loads a file without the section and with an empty one' {
        foreach ($section in '', 'LightScan = @{}') {
            $path = New-SettingsFile -Name 'light-none.psd1' -Section $section

            { Get-SPSInventorySetting -Path $path } | Should -Not -Throw
        }
    }

    It 'loads a file that has both Collectors and LightScan, and a signal that has a weight in the light list' {
        $path = New-SettingsFile -Name 'light-both.psd1' -Section @"
Collectors = @{ Exclude = @('HtmlFileCount') }
    LightScan = @{ AboveSizeGB = 1000; Exclude = @('FileVersionCount') }
"@

        { Get-SPSInventorySetting -Path $path } | Should -Not -Throw
    }

    It 'rejects a LightScan that is not a hashtable, naming the file' {
        $path = New-SettingsFile -Name 'light-type.psd1' -Section 'LightScan = 500'

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage "*light-type.psd1*the 'LightScan' section must be a hashtable*"
    }

    It 'rejects a setting that is not AboveSizeGB or Exclude, naming the file' {
        $path = New-SettingsFile -Name 'light-key.psd1' -Section "LightScan = @{ AboveSize = 500; Exclude = @('FileVersionCount') }"

        { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage '*light-key.psd1*LightScan.AboveSize is not a setting of the LightScan section*'
    }

    It 'rejects a section that has a size and no list, and one that has a list and no size, naming the file' {
        $noList = New-SettingsFile -Name 'light-nolist.psd1' -Section 'LightScan = @{ AboveSizeGB = 500 }'
        $noSize = New-SettingsFile -Name 'light-nosize.psd1' -Section "LightScan = @{ Exclude = @('FileVersionCount') }"

        { Get-SPSInventorySetting -Path $noList } | Should -Throw -ExpectedMessage '*light-nolist.psd1*LightScan.Exclude must name at least one collector*'
        { Get-SPSInventorySetting -Path $noSize } | Should -Throw -ExpectedMessage '*light-nosize.psd1*LightScan.AboveSizeGB is missing*'
    }

    It 'rejects a size that is not a number greater than 0, naming the file' {
        foreach ($size in "'500'", '0', '-1', '$true') {
            $path = New-SettingsFile -Name 'light-size.psd1' -Section "LightScan = @{ AboveSizeGB = $size; Exclude = @('FileVersionCount') }"

            { Get-SPSInventorySetting -Path $path } | Should -Throw -ExpectedMessage '*light-size.psd1*LightScan.AboveSizeGB must be a number greater than 0*'
        }
    }

    It 'rejects a collector that cannot be skipped, naming the file and LightScan.Exclude' {
        $unknown = New-SettingsFile -Name 'light-unknown.psd1' -Section "LightScan = @{ AboveSizeGB = 500; Exclude = @('FileVersions') }"
        $mandatory = New-SettingsFile -Name 'light-mandatory.psd1' -Section "LightScan = @{ AboveSizeGB = 500; Exclude = @('Workflow2010Count') }"

        { Get-SPSInventorySetting -Path $unknown } | Should -Throw -ExpectedMessage "*light-unknown.psd1*LightScan.Exclude names 'FileVersions', which is not a collector that can be skipped*"
        { Get-SPSInventorySetting -Path $mandatory } | Should -Throw -ExpectedMessage '*light-mandatory.psd1*LightScan.Exclude cannot skip Workflow2010Count: it is mandatory*'
    }
}

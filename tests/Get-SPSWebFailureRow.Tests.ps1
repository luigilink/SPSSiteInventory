# Behavior tests for Get-SPSWebFailureRow: the row of the web report for a site collection whose webs could not be listed. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Get-Row {
        param ([string]$Url = 'https://intranet.contoso.com/sites/locked', [string]$Message = 'Access to this Web site has been blocked.', $Seconds = $null)
        if ($null -eq $Seconds) {
            & $script:Module { param ($U, $M) Get-SPSWebFailureRow -SiteUrl $U -Message $M } $Url $Message
        }
        else {
            & $script:Module { param ($U, $M, $S) Get-SPSWebFailureRow -SiteUrl $U -Message $M -Seconds $S } $Url $Message $Seconds
        }
    }
}

Describe 'Get-SPSWebFailureRow' {
    It 'stands for the root web, and gives only what the URL says: depth 0, no relative URL, no parent' {
        $row = Get-Row -Url 'https://intranet.contoso.com/sites/locked'

        $row.SiteUrl | Should -Be 'https://intranet.contoso.com/sites/locked'
        $row.WebUrl | Should -Be 'https://intranet.contoso.com/sites/locked'
        $row.Depth | Should -Be 0
        $row.RelativeUrl | Should -BeExactly ''
        $row.ParentWebUrl | Should -BeExactly ''
    }

    It 'leaves everything that has to be read empty, so that nothing that was not read is taken for 0, False or an empty text' {
        $row = Get-Row

        foreach ($name in 'Title', 'IsAppWeb', 'Template', 'TemplateLanguageLcid', 'TemplateLanguageTag', 'HasUniquePermissions', 'LastModified', 'ListCount', 'LibraryCount', 'CustomFarmFeatureCount', 'CustomFarmFeatureSolutions', 'CustomFarmFeatureNames') {
            $row.PSObject.Properties[$name].Value | Should -BeNullOrEmpty -Because "$name was not read"
            $row.PSObject.Properties[$name].Value | Should -Not -BeExactly '' -Because "$name was not read, which is not an empty text"
        }
    }

    It 'is marked incomplete and says why, in one line' {
        $row = Get-Row -Message "Access to this Web site has been blocked.`r`n`r`nPlease   contact the administrator."

        $row.WebInventoryComplete | Should -BeFalse
        $row.WebInventoryWarnings | Should -Be 'The webs of the site collection could not be listed: Access to this Web site has been blocked. Please contact the administrator.'
    }

    It 'gives the time of the attempt in seconds, rounded to hundredths, and 0 without it' {
        (Get-Row -Seconds 1.23456).ScanSeconds | Should -Be 1.23
        (Get-Row).ScanSeconds | Should -Be 0
        (Get-Row -Seconds 1.23456).ScanSeconds | Should -BeOfType [double]
    }

    It 'rejects a negative time' {
        { Get-Row -Seconds -1 } | Should -Throw
    }

    It 'has the properties of the rows of Get-SPSWebInventory, in the same order, so that the files of the report have the same columns for it' {
        Mock Add-SPSInventoryEvent -ModuleName SPSSiteInventory.Common { }
        $web = [PSCustomObject]@{
            Url = 'https://intranet.contoso.com/sites/team'; Title = 'Team'; WebTemplate = 'STS'; Configuration = '0'; Language = 1033
            HasUniqueRoleAssignments = $true; LastItemModifiedDate = [datetime]'2026-03-04T05:06:07'; Lists = @(); Features = @()
        }
        $web | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
        $collected = @(Get-SPSWebInventory -Site ([PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team'; AllWebs = @($web) }))

        @((Get-Row).PSObject.Properties.Name) | Should -Be @($collected[0].PSObject.Properties.Name)
    }
}

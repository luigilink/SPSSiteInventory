# Behavior tests for Get-SPSFeatureDefinitionDetail: the name and the title of a feature definition of the farm (pure, no farm needed).
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Get-Detail {
        param ($Definition, [string]$Culture = '')
        if ($Culture) {
            & $script:Module { param ($D, $C) Get-SPSFeatureDefinitionDetail -Definition $D -Culture ([System.Globalization.CultureInfo]::GetCultureInfo($C)) } $Definition $Culture
        }
        else {
            & $script:Module { param ($D) Get-SPSFeatureDefinitionDetail -Definition $D } $Definition
        }
    }

    # A definition that gives its title for a culture, as SPFeatureDefinition does. The cultures that it was asked for are kept.
    function New-Definition {
        param ([string]$Name = 'Contoso.HomePage', [hashtable]$TitleByCulture = @{ 'en-US' = 'Contoso home page' }, [bool]$GetTitleFails = $false)
        $definition = [PSCustomObject]@{ DisplayName = $Name; TitleByCulture = $TitleByCulture; GetTitleFails = $GetTitleFails; AskedCulture = [System.Collections.Generic.List[System.String]]::new() }
        $definition | Add-Member -MemberType ScriptMethod -Name GetTitle -Value {
            param ($Culture)
            $this.AskedCulture.Add($Culture.Name)
            if ($this.GetTitleFails) { throw 'The resources of the feature cannot be read.' }
            [System.String]$this.TitleByCulture[$Culture.Name]
        }
        $definition
    }
}

Describe 'Get-SPSFeatureDefinitionDetail' {
    It 'gives the name of the feature and its title for the culture that it is given' {
        $definition = New-Definition -TitleByCulture @{ 'en-US' = 'Contoso home page'; 'fr-FR' = 'Page d''accueil Contoso' }

        $detail = Get-Detail -Definition $definition -Culture 'fr-FR'

        $detail.Name | Should -Be 'Contoso.HomePage'
        $detail.Title | Should -Be 'Page d''accueil Contoso'
        @($definition.AskedCulture) | Should -Be @('fr-FR')
    }

    It 'asks for the title in the UI culture of the session when no culture is given' {
        $definition = New-Definition -TitleByCulture @{ ([System.Globalization.CultureInfo]::CurrentUICulture.Name) = 'The title' }

        $detail = Get-Detail -Definition $definition

        $detail.Title | Should -Be 'The title'
        @($definition.AskedCulture) | Should -Be @([System.Globalization.CultureInfo]::CurrentUICulture.Name)
    }

    It 'trims the name and the title' {
        $definition = New-Definition -Name '  Contoso.HomePage ' -TitleByCulture @{ 'en-US' = "  Contoso home page`t" }

        $detail = Get-Detail -Definition $definition -Culture 'en-US'

        $detail.Name | Should -BeExactly 'Contoso.HomePage'
        $detail.Title | Should -BeExactly 'Contoso home page'
    }

    It 'falls back on the Title property when GetTitle fails or gives nothing: <Case>' -ForEach @(
        @{ Case = 'it fails'; Fails = $true; Titles = @{ 'en-US' = 'Not read' } }
        @{ Case = 'it gives an empty text'; Fails = $false; Titles = @{} }
        @{ Case = 'it gives blanks'; Fails = $false; Titles = @{ 'en-US' = '   ' } }
    ) {
        $definition = New-Definition -TitleByCulture $Titles -GetTitleFails $Fails
        $definition | Add-Member -NotePropertyName Title -NotePropertyValue 'Title of the property'

        (Get-Detail -Definition $definition -Culture 'en-US').Title | Should -Be 'Title of the property'
    }

    It 'prefers GetTitle to the Title property, which does not resolve the resources of the feature' {
        $definition = New-Definition -TitleByCulture @{ 'en-US' = 'Resolved title' }
        $definition | Add-Member -NotePropertyName Title -NotePropertyValue '$Resources:Contoso,Feature_Title;'

        (Get-Detail -Definition $definition -Culture 'en-US').Title | Should -Be 'Resolved title'
    }

    It 'does not take a resource reference that was not resolved for a title: <Case>' -ForEach @(
        @{ Case = 'GetTitle gives it and Title is a title'; Fails = $false; Titles = @{ 'en-US' = '$Resources:Contoso,Feature_Title;' }; Property = 'Title of the property'; Expected = 'Title of the property' }
        @{ Case = 'GetTitle fails and Title is it'; Fails = $true; Titles = @{}; Property = '$Resources:Contoso,Feature_Title;'; Expected = '' }
        @{ Case = 'GetTitle and Title give it'; Fails = $false; Titles = @{ 'en-US' = '$Resources:Contoso,Feature_Title;' }; Property = ' $resources:core,Feature_Title; '; Expected = '' }
    ) {
        $definition = New-Definition -TitleByCulture $Titles -GetTitleFails $Fails
        $definition | Add-Member -NotePropertyName Title -NotePropertyValue $Property

        (Get-Detail -Definition $definition -Culture 'en-US').Title | Should -BeExactly $Expected
    }

    It 'gives empty texts, and does not throw, for a definition that has nothing to read' -ForEach @(
        @{ Case = 'an object without members'; Definition = [PSCustomObject]@{} }
        @{ Case = 'nothing'; Definition = $null }
    ) {
        $detail = Get-Detail -Definition $Definition

        $detail.Name | Should -BeExactly ''
        $detail.Title | Should -BeExactly ''
    }

    It 'gives the title when the name cannot be read, and the name when the title cannot' {
        $noName = New-Definition
        $noName.PSObject.Properties.Remove('DisplayName')
        $noName | Add-Member -MemberType ScriptProperty -Name DisplayName -Value { throw 'The name cannot be read.' }
        $noTitle = New-Definition -GetTitleFails $true

        $first = Get-Detail -Definition $noName -Culture 'en-US'
        $second = Get-Detail -Definition $noTitle -Culture 'en-US'

        $first.Name | Should -BeExactly ''
        $first.Title | Should -Be 'Contoso home page'
        $second.Name | Should -Be 'Contoso.HomePage'
        $second.Title | Should -BeExactly ''
    }
}

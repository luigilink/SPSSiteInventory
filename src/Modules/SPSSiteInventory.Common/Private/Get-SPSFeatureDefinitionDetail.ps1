function Get-SPSFeatureDefinitionDetail {
    <#
        .SYNOPSIS
        Reads the name and the title of a feature definition of the farm, as far as SharePoint gives them.

        .DESCRIPTION
        A feature definition (SPFeatureDefinition) has a DisplayName, which is the name of the folder of the
        feature, and a title that is localized: GetTitle gives it for a culture, with the resource references of
        the feature resolved. The title is read for the culture that is given (the UI culture of the session by
        default), and falls back on the Title property when GetTitle is not there, fails or does not resolve the
        title. A title that is only a resource reference, such as $Resources:Contoso,Title;, was not resolved: it is
        not a title, and reads as an empty string, so that the package of the solution can give one.

        A value that cannot be read is an empty string. The function does not throw, so that one definition that
        cannot be read does not stop the map of the farm solutions.

        Private because it is an implementation detail of Get-SPSFarmSolutionMap.

        .PARAMETER Definition
        The feature definition, from Get-SPFeature.

        .PARAMETER Culture
        The culture of the title. Defaults to the UI culture of the session.

        .EXAMPLE
        Get-SPSFeatureDefinitionDetail -Definition $definition
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [System.Object]
        $Definition,

        [Parameter()]
        [System.Globalization.CultureInfo]
        $Culture = [System.Globalization.CultureInfo]::CurrentUICulture
    )

    $name = ''
    $title = ''
    $unresolved = '^\$Resources:'
    if ($null -ne $Definition) {
        try {
            $name = ([System.String]$Definition.DisplayName).Trim()
        }
        catch {
            Write-Verbose -Message "Could not read the name of a feature definition: $($_.Exception.Message)"
        }
        try {
            $title = ([System.String]$Definition.GetTitle($Culture)).Trim()
        }
        catch {
            Write-Verbose -Message "Could not read the title of the feature definition '$name' with GetTitle: $($_.Exception.Message)"
        }
        if ([System.String]::IsNullOrWhiteSpace($title) -or $title -match $unresolved) {
            $title = ''
            try {
                $title = ([System.String]$Definition.Title).Trim()
            }
            catch {
                Write-Verbose -Message "Could not read the title of the feature definition '$name': $($_.Exception.Message)"
            }
            if ($title -match $unresolved) {
                $title = ''
            }
        }
    }

    return [PSCustomObject]@{
        Name  = $name
        Title = $title
    }
}

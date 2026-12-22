function ConvertTo-SPSCustomFeatureRow {
    <#
        .SYNOPSIS
        Turns the entries of Add-SPSCustomFeatureActivation into the rows of the custom farm feature report.

        .DESCRIPTION
        Returns one row for each feature that a site collection activates, and for each scope: the site collection,
        the id, the name, the title and the scope of the feature, the farm solution that ships it, whether that
        solution is full-trust code, the number of activations (1 for a feature of the site collection, the number
        of webs for a feature of Web scope) and the first web that activates it.

        The name, the title and the solution come from the catalog (see Get-SPSCustomFeatureCatalog). Without a
        catalog, or for a feature that it does not list, they are empty strings and the row still names the id.

        The rows are in order of solution, then of title (or of name when there is no title), then of id, so that
        the rows of a solution come together.

        Private because it is an implementation detail of Get-SPSSiteCustomization and Get-SPSWebInventory.

        .PARAMETER Table
        The entries of the site collection (from Add-SPSCustomFeatureActivation).

        .PARAMETER SiteUrl
        The URL of the site collection.

        .PARAMETER Catalog
        Optional catalog from Get-SPSCustomFeatureCatalog.

        .EXAMPLE
        ConvertTo-SPSCustomFeatureRow -Table $table -SiteUrl $site.Url -Catalog $catalog
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.Dictionary[System.String, System.Object]]
        $Table,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [System.String]
        $SiteUrl,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary]
        $Catalog = $null
    )

    if ($Table.Count -eq 0) {
        return @()
    }

    $row = foreach ($entry in $Table.Values) {
        $item = $null
        if ($null -ne $Catalog -and $Catalog.Contains($entry.FeatureId)) {
            $item = $Catalog[$entry.FeatureId]
        }
        [PSCustomObject]@{
            SiteUrl         = $SiteUrl
            FeatureId       = $entry.FeatureId
            FeatureName     = $(if ($null -ne $item) { [System.String]$item.FeatureName } else { '' })
            FeatureTitle    = $(if ($null -ne $item) { [System.String]$item.FeatureTitle } else { '' })
            Scope           = $entry.Scope
            SolutionName    = $(if ($null -ne $item) { [System.String]$item.SolutionName } else { '' })
            IsFullTrust     = [System.Boolean]$entry.IsFullTrust
            ActivationCount = [System.Int32]$entry.ActivationCount
            FirstWebUrl     = [System.String]$entry.FirstWebUrl
        }
    }

    return @($row | Sort-Object -Property @{ Expression = { $_.SolutionName } }, @{ Expression = { if ($_.FeatureTitle) { $_.FeatureTitle } else { $_.FeatureName } } }, @{ Expression = { $_.FeatureId } }, @{ Expression = { $_.Scope } })
}

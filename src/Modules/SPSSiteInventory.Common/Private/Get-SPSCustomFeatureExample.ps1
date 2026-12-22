function Get-SPSCustomFeatureExample {
    <#
        .SYNOPSIS
        Writes the rows of the custom farm feature report as the examples of a site collection.

        .DESCRIPTION
        Gives up to five rows, the features that most webs activate first (a feature of the site collection counts
        for one), as text separated by '; ': the title of the feature (its name when it has no title, its id when
        it has no name), its scope, for a feature of Web scope the number of webs that activate it, and the farm
        solution that ships it. The text goes in the inventory record, so that the CSV file and the detail of a
        site collection in the HTML report say which features the site collection activates.

        Private because it is an implementation detail of Get-SPSSiteCustomization.

        .PARAMETER Row
        The rows from ConvertTo-SPSCustomFeatureRow.

        .PARAMETER Maximum
        The number of rows to show. Defaults to 5.

        .EXAMPLE
        Get-SPSCustomFeatureExample -Row $rows
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $Row = @(),

        [Parameter()]
        [ValidateRange(1, 100)]
        [System.Int32]
        $Maximum = 5
    )

    $getLabel = {
        param ($Item)
        if ($Item.FeatureTitle) { [System.String]$Item.FeatureTitle } elseif ($Item.FeatureName) { [System.String]$Item.FeatureName } else { [System.String]$Item.FeatureId }
    }
    $first = @($Row | Where-Object { $null -ne $_ } |
            Sort-Object -Property @{ Expression = { [System.Int32]$_.ActivationCount }; Descending = $true }, @{ Expression = { [System.String]$_.SolutionName } }, @{ Expression = { & $getLabel $_ } }, @{ Expression = { [System.String]$_.FeatureId } } |
            Select-Object -First $Maximum)

    $text = foreach ($item in $first) {
        $detail = [System.Collections.Generic.List[System.String]]::new()
        $detail.Add(('{0} scope' -f $item.Scope))
        if ([System.String]$item.Scope -eq 'Web') {
            $detail.Add(('{0} web(s)' -f [System.Int32]$item.ActivationCount))
        }
        if ($item.SolutionName) {
            $detail.Add(('solution {0}' -f $item.SolutionName))
        }
        '{0} ({1})' -f (& $getLabel $item), ($detail -join ', ')
    }

    return (@($text) -join '; ')
}

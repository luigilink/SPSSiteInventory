function Add-SPSCustomFeatureActivation {
    <#
        .SYNOPSIS
        Counts one activation of a custom farm feature in the table of a site collection.

        .DESCRIPTION
        A feature that is activated on the site collection itself (Site scope) is counted once. A feature of Web
        scope is activated on each web, so the table keeps one entry for the feature, with the number of webs that
        activate it and the first of them: a site collection with a thousand webs does not get a thousand entries.
        The entries are keyed by scope and feature id, without regard to case, and the rows of the report are made
        from them (see ConvertTo-SPSCustomFeatureRow).

        Private because it is an implementation detail of Get-SPSSiteCustomization and Get-SPSWebInventory.

        .PARAMETER Table
        The entries of the site collection, as a dictionary that is created for it.

        .PARAMETER FeatureId
        The id of the feature definition, in lower case and without braces.

        .PARAMETER Scope
        Site when the feature is activated on the site collection, Web when it is activated on a web.

        .PARAMETER WebUrl
        The URL of the web, for a feature of Web scope. It is kept for the first activation.

        .PARAMETER IsFullTrust
        Whether the feature belongs to a full-trust solution.

        .EXAMPLE
        Add-SPSCustomFeatureActivation -Table $table -FeatureId $featureId -Scope 'Web' -WebUrl $web.Url
    #>
    [CmdletBinding()]
    [OutputType([System.Void])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.Dictionary[System.String, System.Object]]
        $Table,

        [Parameter(Mandatory = $true)]
        [System.String]
        $FeatureId,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Site', 'Web')]
        [System.String]
        $Scope,

        [Parameter()]
        [AllowEmptyString()]
        [System.String]
        $WebUrl = '',

        [Parameter()]
        [System.Boolean]
        $IsFullTrust = $false
    )

    $key = '{0}|{1}' -f $Scope, $FeatureId
    $entry = $null
    if (-not $Table.TryGetValue($key, [ref]$entry)) {
        $entry = [PSCustomObject]@{
            FeatureId       = $FeatureId
            Scope           = $Scope
            IsFullTrust     = $IsFullTrust
            ActivationCount = 0
            FirstWebUrl     = $WebUrl
        }
        $Table.Add($key, $entry)
    }
    $entry.ActivationCount++
}

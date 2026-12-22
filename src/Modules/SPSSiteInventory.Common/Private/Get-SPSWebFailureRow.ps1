function Get-SPSWebFailureRow {
    <#
        .SYNOPSIS
        Makes the row of the web report for a site collection whose webs could not be listed.

        .DESCRIPTION
        A site collection that is locked with NoAccess, or that cannot be opened, gives no web to read. Leaving it
        out of the web report would take it for a site collection without webs, and nobody would know that a whole
        site collection is missing from the list of the sites to create. So it gets one row, for its root web, as
        the inventory keeps a partial record for it.

        The row says only what the URL says: the root web is the site collection (WebUrl), at depth 0 (Depth),
        with no relative URL and no parent. Everything that has to be read is empty ($null), WebInventoryComplete is
        False and WebInventoryWarnings gives the reason. The webs below the root web are not in the report, and
        the row cannot say how many there are: the SubWebCount of the inventory is empty for such a site collection.

        The row has the properties of the rows of Get-SPSWebInventory, in the same order, so that the files of the
        report have the same columns for it.

        Private because it is an implementation detail of Invoke-SPSWebReport.

        .PARAMETER SiteUrl
        The URL of the site collection.

        .PARAMETER Message
        Why the webs could not be listed. The line breaks and the repeated spaces of an error of SharePoint are made
        one space, so that the cell stays on one line.

        .PARAMETER Seconds
        How long the attempt took.

        .EXAMPLE
        Get-SPSWebFailureRow -SiteUrl 'https://intranet.contoso.com/sites/locked' -Message 'Access to this Web site has been blocked.' -Seconds 0.2
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [System.String]
        $SiteUrl,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [System.String]
        $Message,

        [Parameter()]
        [ValidateRange(0, 3153600000)]
        [System.Double]
        $Seconds = 0
    )

    [PSCustomObject]@{
        SiteUrl                    = $SiteUrl
        WebUrl                     = $SiteUrl
        Title                      = $null
        RelativeUrl                = ''
        Depth                      = 0
        ParentWebUrl               = ''
        IsAppWeb                   = $null
        Template                   = $null
        TemplateLanguageLcid       = $null
        TemplateLanguageTag        = $null
        HasUniquePermissions       = $null
        LastModified               = $null
        ListCount                  = $null
        LibraryCount               = $null
        CustomFarmFeatureCount     = $null
        CustomFarmFeatureSolutions = $null
        CustomFarmFeatureNames     = $null
        ScanSeconds                = [System.Math]::Round($Seconds, 2)
        WebInventoryComplete       = $false
        WebInventoryWarnings       = 'The webs of the site collection could not be listed: {0}' -f ($Message -replace '\s+', ' ').Trim()
    }
}

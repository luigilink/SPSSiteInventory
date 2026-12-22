function Get-SPSWebReportOption {
    <#
        .SYNOPSIS
        Reads and validates the WebReport section of the inventory settings.

        .DESCRIPTION
        The inventory has one row for each site collection, and a subsite only shows as a count and a few
        examples. A migration that gives every subsite a site of its own needs one row for each web.
        WebReport.Enabled (default $false) turns on the web report: the scan then reads the webs of every
        site collection in a pass of its own, and writes the *-webs-* CSV and JSON files. The report is
        off by default, also when the section is missing, so that a scan reads the webs once, as in the
        earlier versions.

        A value that is not a boolean is rejected instead of being coerced: the string 'false' would count
        as $true and turn the report on. So is a key of the section other than Enabled: a misspelled
        setting, such as Enable, would otherwise leave the report off, and nobody would know.

        Private because it is an implementation detail of the settings loader and of the orchestrator, which
        share it so that the default and the validation live in one place.

        .PARAMETER Settings
        The WebReport section, or nothing when the settings file has none.

        .EXAMPLE
        (Get-SPSWebReportOption -Settings @{ Enabled = $true }).Enabled
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary]
        $Settings = @{}
    )

    $enabled = $false
    if ($null -ne $Settings) {
        foreach ($key in $Settings.Keys) {
            if (-not ([System.String]$key).Equals('Enabled', [System.StringComparison]::OrdinalIgnoreCase)) {
                throw ('WebReport.{0} is not a setting of the WebReport section. The only setting is Enabled, for example Enabled = $true.' -f $key)
            }
            $value = $Settings[$key]
            if ($value -isnot [System.Boolean]) {
                throw 'WebReport.Enabled must be $true or $false.'
            }
            $enabled = $value
        }
    }

    [PSCustomObject]@{
        Enabled = $enabled
    }
}

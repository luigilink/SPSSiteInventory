function Get-SPSNotCollectedSignalName {
    <#
        .SYNOPSIS
        Lists the signals of a site collection that were not collected.

        .DESCRIPTION
        The NotCollectedSignals column of the inventory record, and the signal of the same name that
        Get-SPSSiteCustomization returns, name the signals that were not collected, as the names of their columns
        separated by semicolons. A signal is not collected when the operator skipped its collector (Collectors.Exclude
        of the settings) or when its source could not be read: its count is then empty and not 0, because a 0 would
        say that the site collection was looked at and has none.

        This function reads that text the same way for every part of the report: it trims each name, leaves out an
        empty one and a name that is repeated, and keeps the order. A record that has no such column, such as one
        written by an earlier version, gives $null here: a $null and an empty text both give nothing.

        Private because it is an implementation detail of the HTML report and of the scoring. The result can be
        empty: wrap the call in @() to get an array.

        .PARAMETER Value
        The text of the NotCollectedSignals column or signal, or $null.

        .EXAMPLE
        Get-SPSNotCollectedSignalName -Value $record.NotCollectedSignals
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.Object]
        $Value
    )

    $seen = [System.Collections.Generic.HashSet[System.String]]::new([System.StringComparer]::Ordinal)
    foreach ($part in ([System.String]$Value).Split(';')) {
        $name = $part.Trim()
        if ($name.Length -gt 0 -and $seen.Add($name)) {
            $name
        }
    }
}

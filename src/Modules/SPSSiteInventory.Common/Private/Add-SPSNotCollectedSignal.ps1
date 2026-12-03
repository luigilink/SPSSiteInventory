function Add-SPSNotCollectedSignal {
    <#
        .SYNOPSIS
        Marks signals of a site collection as not collected.

        .DESCRIPTION
        A signal that was not collected is not a signal at 0: nobody looked, so nothing can be said about the site
        collection. This function is the one place that says so, whatever the reason (the operator skipped the
        collector with Collectors.Exclude, or the source cannot be read). For each name it empties the signal in the
        hashtable (a $null, which the CSV and JSON files write as an empty value, and which the scoring and the
        reports do not take for a count) and any Column that goes with it (the examples of the signal), and it adds
        the name to the NotCollectedSignals signal: the names separated by a semicolon, in the order in which they
        were first given, without repeats. The reports and the scoring read that signal, see
        Get-SPSNotCollectedSignalName.

        Private because it is an implementation detail of the collection of the signals.

        .PARAMETER Signals
        The hashtable of signals that Get-SPSSiteCustomization builds. It is changed in place.

        .PARAMETER Name
        The signals that were not collected.

        .PARAMETER Column
        The other values of the hashtable that describe those signals, such as their examples, to empty too.

        .EXAMPLE
        Add-SPSNotCollectedSignal -Signals $signals -Name 'Workflow2013Count', 'Workflow2013RunningInstanceCount'
    #>
    [CmdletBinding()]
    [OutputType([System.Void])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]
        $Signals,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.String[]]
        $Name,

        [Parameter()]
        [System.String[]]
        $Column = @()
    )

    $names = [System.Collections.Generic.List[System.String]]::new()
    foreach ($existing in @(Get-SPSNotCollectedSignalName -Value $Signals['NotCollectedSignals'])) {
        $names.Add($existing)
    }
    foreach ($signalName in $Name) {
        if (-not $names.Contains($signalName)) {
            $names.Add($signalName)
        }
        $Signals[$signalName] = $null
    }
    foreach ($columnName in $Column) {
        $Signals[$columnName] = $null
    }
    $Signals['NotCollectedSignals'] = $names -join '; '
}

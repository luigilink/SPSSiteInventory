function Get-SPSCollectorOption {
    <#
        .SYNOPSIS
        Reads and validates the Collectors section of the inventory settings.

        .DESCRIPTION
        Every site collection is read by collectors, and some of them are slow on a very large farm
        (the one that reads the versions of every file, the one that pages through every library to find
        the checked-out files). Collectors.Exclude names the signals whose collection the operator skips.
        There is no exclusion by default, also when the section is missing, and the scan is then the one of
        the earlier versions.

        The names are those of the signals, matched without regard to case and returned as written below:
        FileVersionCount, CheckedOutFileCount, HtmlFileCount, LargeExcelFileCount, SiteNotebookCount, and
        AudienceTargetedListCount or AudienceTargetedItemCount (one scan gives both counts, so either name
        skips it and both counts are not collected). Workflow2010Count and InfoPathFormCount are mandatory:
        they are cheap and they are the core of the assessment, so they are rejected with a message that
        says so. A name that is not a collector that can be skipped is rejected too, instead of being
        ignored: a misspelled name would otherwise skip nothing and nobody would know. So is a key of the
        section other than Exclude, and a value that is not a name or a list of names.

        A skipped signal is not collected, which is not the same as 0. The result tells what the reports must
        say, so that a 0 never means "not looked at": NotCollected has the signals, Column the columns of the
        record that are left empty (the signals and their examples), and ScoredNotCollected those of the
        signals that have a weight in Scoring.Weights, or are in Scoring.BlockingSignals, when Scoring is
        given: the score of a site collection leaves them out, and the operator gets a warning.

        Add-SPSNotCollectedSignal records a signal as not collected in the same way for any other reason
        (a source that cannot be read, for example).

        Private because it is an implementation detail of the settings loader, of the orchestrator and of
        the collection of the signals, which share it so that the catalog and the validation live in one place.

        .PARAMETER Settings
        The Collectors section, or nothing when the settings file has none.

        .PARAMETER Scoring
        The Scoring section, to tell which skipped signals have a weight or are blocking. Optional.

        .PARAMETER SettingName
        The name of the setting that holds the list, in the messages of the errors. It is Collectors.Exclude by
        default; the LightScan section has a list of the same names, and gives LightScan.Exclude.

        .EXAMPLE
        (Get-SPSCollectorOption -Settings @{ Exclude = @('FileVersionCount') }).NotCollected
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary]
        $Settings = @{},

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary]
        $Scoring = $null,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [System.String]
        $SettingName = 'Collectors.Exclude'
    )

    # In the order of the reports. A collector can give several signals, and each signal its own examples.
    $catalog = @(
        @{ Name = 'FileVersionCount'; Signal = @('FileVersionCount'); Column = @('FileVersionCount', 'FileVersionExamples') }
        @{ Name = 'CheckedOutFileCount'; Signal = @('CheckedOutFileCount'); Column = @('CheckedOutFileCount', 'CheckedOutFileExamples') }
        @{ Name = 'HtmlFileCount'; Signal = @('HtmlFileCount'); Column = @('HtmlFileCount', 'HtmlFileExamples') }
        @{ Name = 'LargeExcelFileCount'; Signal = @('LargeExcelFileCount'); Column = @('LargeExcelFileCount', 'LargeExcelFileExamples') }
        @{ Name = 'AudienceTargetedListCount'; Signal = @('AudienceTargetedListCount', 'AudienceTargetedItemCount'); Column = @('AudienceTargetedListCount', 'AudienceTargetedItemCount', 'AudienceTargetedExamples') }
        @{ Name = 'AudienceTargetedItemCount'; Signal = @('AudienceTargetedListCount', 'AudienceTargetedItemCount'); Column = @('AudienceTargetedListCount', 'AudienceTargetedItemCount', 'AudienceTargetedExamples') }
        @{ Name = 'SiteNotebookCount'; Signal = @('SiteNotebookCount'); Column = @('SiteNotebookCount', 'SiteNotebookExamples') }
    )
    $mandatory = @('Workflow2010Count', 'InfoPathFormCount')
    $supportedText = ($catalog | ForEach-Object { $_.Name }) -join ', '

    $requested = [System.Collections.Generic.List[System.String]]::new()
    if ($null -ne $Settings) {
        foreach ($key in $Settings.Keys) {
            if (-not ([System.String]$key).Equals('Exclude', [System.StringComparison]::OrdinalIgnoreCase)) {
                throw ('Collectors.{0} is not a setting of the Collectors section. The only setting is Exclude, for example Exclude = @(''FileVersionCount'').' -f $key)
            }
        }
        if ($Settings.Contains('Exclude') -and $null -ne $Settings['Exclude']) {
            $excludeValue = $Settings['Exclude']
            if ($excludeValue -is [System.Collections.IDictionary] -or
                ($excludeValue -isnot [System.String] -and $excludeValue -isnot [System.Collections.IEnumerable])) {
                throw ('{0} must be a list of signal names, for example @(''FileVersionCount'', ''CheckedOutFileCount'').' -f $SettingName)
            }
            foreach ($entry in @($excludeValue)) {
                if ($entry -isnot [System.String] -or [System.String]::IsNullOrWhiteSpace($entry)) {
                    throw ('{0} must be a list of signal names, for example @(''FileVersionCount'', ''CheckedOutFileCount'').' -f $SettingName)
                }
                $requested.Add($entry.Trim())
            }
        }
    }

    $exclude = [System.Collections.Generic.List[System.String]]::new()
    $notCollected = [System.Collections.Generic.List[System.String]]::new()
    $column = [System.Collections.Generic.List[System.String]]::new()
    $entryByName = @{}
    foreach ($requestedName in $requested) {
        $mandatoryName = $mandatory | Where-Object { $_.Equals($requestedName, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if ($mandatoryName) {
            throw ('{0} cannot skip {1}: it is mandatory, because it is cheap to collect and it is the core of the assessment.' -f $SettingName, $mandatoryName)
        }
        $entry = $catalog | Where-Object { $_.Name.Equals($requestedName, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if ($null -eq $entry) {
            throw ('{0} names ''{1}'', which is not a collector that can be skipped. Check the name; the collectors that can be skipped are: {2}.' -f $SettingName, $requestedName, $supportedText)
        }
        $entryByName[$entry.Name] = $entry
    }
    foreach ($entry in $catalog) {
        if (-not $entryByName.ContainsKey($entry.Name)) {
            continue
        }
        $exclude.Add($entry.Name)
        foreach ($signalName in $entry.Signal) {
            if (-not $notCollected.Contains($signalName)) { $notCollected.Add($signalName) }
        }
        foreach ($columnName in $entry.Column) {
            if (-not $column.Contains($columnName)) { $column.Add($columnName) }
        }
    }

    $scoredNotCollected = [System.Collections.Generic.List[System.String]]::new()
    if ($null -ne $Scoring) {
        $weights = $Scoring['Weights']
        $blocking = @($Scoring['BlockingSignals'])
        foreach ($signalName in $notCollected) {
            $hasWeight = $false
            if ($weights -is [System.Collections.IDictionary] -and $weights.Contains($signalName)) {
                $hasWeight = (ConvertTo-SPSSignalNumber -Value $weights[$signalName]) -ne 0
            }
            if ($hasWeight -or $blocking -contains $signalName) {
                $scoredNotCollected.Add($signalName)
            }
        }
    }

    [PSCustomObject]@{
        Exclude = [System.String[]]$exclude.ToArray()
        NotCollected = [System.String[]]$notCollected.ToArray()
        Column = [System.String[]]$column.ToArray()
        ScoredNotCollected = [System.String[]]$scoredNotCollected.ToArray()
    }
}

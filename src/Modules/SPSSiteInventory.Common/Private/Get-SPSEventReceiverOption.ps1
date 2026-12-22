function Get-SPSEventReceiverOption {
    <#
        .SYNOPSIS
        Reads and validates the EventReceivers section of the inventory settings.

        .DESCRIPTION
        The EventReceivers signal counts the event receivers that are registered from a custom assembly. Some
        of them are not business code and need no remediation: an antivirus or a backup agent registers its
        receivers on the lists of every site collection, and one assembly can make almost all the receivers of a
        farm and most of the score. EventReceivers.IgnoreAssemblies names the assemblies whose receivers are
        left out of the signal, and so out of the score. There is nothing to ignore by default, also when the
        section is missing, and the signal is then the one of the earlier versions.

        Each entry is a pattern, matched without regard to case against the name of the assembly (without its
        version and its key, for example TrendMicro.PortalProtect.hookWCUtility) and against its full name
        (with the version, the culture and the public key token). * and ? are the wildcards of -like, so
        TrendMicro.PortalProtect.* names every assembly of a product, and a full name pins the version or the
        key. A receiver that is ignored stays in the event receivers report, with Ignored set to True.

        A pattern that is not a name is rejected instead of being ignored: an empty one, one made only of
        wildcards (it would ignore every receiver, so that nothing is reported), and one that is not a valid
        wildcard pattern. So is a key of the section other than IgnoreAssemblies, and a value that is not a name
        or a list of names. A misspelled setting would otherwise ignore nothing, or too much, and nobody would
        know.

        Private because it is an implementation detail of the settings loader, of the orchestrator and of the
        assessment, which share it so that the validation lives in one place.

        .PARAMETER Settings
        The EventReceivers section, or nothing when the settings file has none.

        .EXAMPLE
        (Get-SPSEventReceiverOption -Settings @{ IgnoreAssemblies = @('TrendMicro.PortalProtect.*') }).IgnoreAssemblies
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

    $requested = [System.Collections.Generic.List[System.String]]::new()
    if ($null -ne $Settings) {
        foreach ($key in $Settings.Keys) {
            if (-not ([System.String]$key).Equals('IgnoreAssemblies', [System.StringComparison]::OrdinalIgnoreCase)) {
                throw ('EventReceivers.{0} is not a setting of the EventReceivers section. The only setting is IgnoreAssemblies, for example IgnoreAssemblies = @(''TrendMicro.PortalProtect.*'').' -f $key)
            }
        }
        if ($Settings.Contains('IgnoreAssemblies') -and $null -ne $Settings['IgnoreAssemblies']) {
            $value = $Settings['IgnoreAssemblies']
            if ($value -is [System.Collections.IDictionary] -or
                ($value -isnot [System.String] -and $value -isnot [System.Collections.IEnumerable])) {
                throw 'EventReceivers.IgnoreAssemblies must be a list of assembly names or patterns, for example @(''TrendMicro.PortalProtect.*'').'
            }
            foreach ($entry in @($value)) {
                if ($entry -isnot [System.String] -or [System.String]::IsNullOrWhiteSpace($entry)) {
                    throw 'EventReceivers.IgnoreAssemblies must be a list of assembly names or patterns, for example @(''TrendMicro.PortalProtect.*'').'
                }
                $requested.Add($entry.Trim())
            }
        }
    }

    $ignore = [System.Collections.Generic.List[System.String]]::new()
    foreach ($pattern in $requested) {
        if (($pattern -replace '[\*\?]', '').Trim().Length -eq 0) {
            throw ('EventReceivers.IgnoreAssemblies cannot have ''{0}'': a pattern made only of wildcards would ignore every event receiver, so that none would be reported. Name the assembly, for example ''TrendMicro.PortalProtect.*''.' -f $pattern)
        }
        # The pattern is compiled when it is first used, so an invalid one only fails here, when it is matched.
        try {
            $null = [System.Management.Automation.WildcardPattern]::new($pattern, [System.Management.Automation.WildcardOptions]::IgnoreCase).IsMatch('Contoso.Agent')
        }
        catch {
            $reason = if ($null -ne $_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
            throw ('EventReceivers.IgnoreAssemblies has ''{0}'', which is not a valid pattern: {1}' -f $pattern, $reason)
        }
        if (-not ($ignore | Where-Object { $_.Equals($pattern, [System.StringComparison]::OrdinalIgnoreCase) })) {
            $ignore.Add($pattern)
        }
    }

    [PSCustomObject]@{
        IgnoreAssemblies = [System.String[]]$ignore.ToArray()
    }
}

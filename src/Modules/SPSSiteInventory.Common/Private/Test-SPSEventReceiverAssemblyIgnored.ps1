function Test-SPSEventReceiverAssemblyIgnored {
    <#
        .SYNOPSIS
        Tells whether the assembly of an event receiver is one that the operator ignores.

        .DESCRIPTION
        EventReceivers.IgnoreAssemblies of the settings lists patterns for the assemblies whose receivers are not
        business code (an antivirus, a backup agent). A pattern is matched, without regard to case, against the
        name of the assembly (the text before the first comma of its full name) and against the full name, so that
        a pattern can name the assembly or pin its version and its public key token. * and ? are wildcards, as in
        -like. A receiver that has no assembly is never ignored, and neither is any receiver when there is no
        pattern.

        Private because it is an implementation detail of Get-SPSSiteCustomization.

        .PARAMETER Assembly
        The assembly of the event receiver, as SharePoint registers it: its full name.

        .PARAMETER Pattern
        The patterns of EventReceivers.IgnoreAssemblies (see Get-SPSEventReceiverOption).

        .EXAMPLE
        Test-SPSEventReceiverAssemblyIgnored -Assembly $receiver.Assembly -Pattern @('TrendMicro.PortalProtect.*')
    #>
    [CmdletBinding()]
    [OutputType([System.Boolean])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [System.String]
        $Assembly,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [System.String[]]
        $Pattern = @()
    )

    if ([System.String]::IsNullOrWhiteSpace($Assembly) -or @($Pattern).Count -eq 0) {
        return $false
    }

    $fullName = $Assembly.Trim()
    $name = ($fullName -split ',', 2)[0].Trim()
    foreach ($entry in $Pattern) {
        if ([System.String]::IsNullOrWhiteSpace($entry)) {
            continue
        }
        $wildcard = [System.Management.Automation.WildcardPattern]::new($entry.Trim(), [System.Management.Automation.WildcardOptions]::IgnoreCase)
        if ($wildcard.IsMatch($name) -or $wildcard.IsMatch($fullName)) {
            return $true
        }
    }

    return $false
}

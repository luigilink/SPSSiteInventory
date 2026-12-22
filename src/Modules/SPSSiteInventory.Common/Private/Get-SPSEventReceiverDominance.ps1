function Get-SPSEventReceiverDominance {
    <#
        .SYNOPSIS
        Finds the assembly that makes more than half of the event receivers of the farm, when nobody ignores it.

        .DESCRIPTION
        An antivirus or a backup agent registers its receivers on the lists of every site collection, so one
        assembly can make almost all the receivers that a farm has and decide most of the score of the
        EventReceivers signal, which then says "many lists" and not "much custom code".

        The function reads the receivers of every site collection by assembly (the receivers that the signal
        counts and the ones that are ignored), as the orchestrator gets them from the assessment
        (EventReceiverAssemblyTotals: one row for each assembly of a site collection, with SiteUrl, AssemblyName,
        PublicKeyToken, ReceiverCount and Ignored). Those totals are the ones of the count, so they do not stop
        at the 200 assemblies and classes that the detail rows keep for a site collection, and they are there
        when the rows could not be built. The function groups the receivers by assembly (its name and its
        public key token, without regard to case, as the HTML report does) and returns the assembly that has
        the most counted receivers when:

        - the receivers that it makes are more than half of all the receivers found, the ignored ones included;
        - there are at least MinimumReceiver receivers in all, because a farm that has a handful of them is not
          a case for a warning; and
        - the receivers are not ignored: an assembly that the operator names in EventReceivers.IgnoreAssemblies
          has been decided on already, and the receivers of an ignored row do not count for it.

        It returns $null otherwise. The result has AssemblyName, PublicKeyToken, ReceiverCount (the counted
        receivers of the assembly), TotalReceiverCount (all those found), Percent (of the total, to one decimal)
        and SiteCount (the site collections where the assembly has counted receivers).

        Private because it is an implementation detail of the orchestrator.

        .PARAMETER Row
        The totals by assembly (EventReceiverAssemblyTotals of the assessment). A row of the event receiver
        report works as well, as it has the same fields.

        .PARAMETER MinimumReceiver
        The fewest receivers, in all, for which the function gives a result. Defaults to 100.

        .EXAMPLE
        Get-SPSEventReceiverDominance -Row $eventReceiverClasses
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $Row = @(),

        [Parameter()]
        [ValidateRange(1, 100000000)]
        [System.Int32]
        $MinimumReceiver = 100
    )

    $rows = @($Row | Where-Object { $null -ne $_ })
    if ($rows.Count -eq 0) {
        return $null
    }

    $total = [System.Int64](($rows | Measure-Object -Property ReceiverCount -Sum).Sum)
    if ($total -lt $MinimumReceiver) {
        return $null
    }

    $assemblyRow = foreach ($assemblyGroup in ($rows | Group-Object -Property { '{0}|{1}' -f ([System.String]$(if ([System.String]$_.AssemblyName) { $_.AssemblyName } else { $_.Assembly })).ToLowerInvariant(), [System.String]$_.PublicKeyToken })) {
        $counted = @($assemblyGroup.Group | Where-Object { -not [System.Boolean]$_.Ignored })
        $first = $assemblyGroup.Group[0]
        [PSCustomObject]@{
            AssemblyName   = if ([System.String]$first.AssemblyName) { [System.String]$first.AssemblyName } else { [System.String]$first.Assembly }
            PublicKeyToken = [System.String]$first.PublicKeyToken
            ReceiverCount  = [System.Int64](($counted | Measure-Object -Property ReceiverCount -Sum).Sum)
            SiteCount      = @($counted | ForEach-Object { [System.String]$_.SiteUrl } | Sort-Object -Unique).Count
        }
    }

    $largest = @($assemblyRow | Sort-Object -Property @{ Expression = { $_.ReceiverCount }; Descending = $true }, @{ Expression = { $_.AssemblyName } }, @{ Expression = { $_.PublicKeyToken } })[0]
    if ($null -eq $largest -or ($largest.ReceiverCount * 2) -le $total) {
        return $null
    }

    [PSCustomObject]@{
        AssemblyName       = $largest.AssemblyName
        PublicKeyToken     = $largest.PublicKeyToken
        ReceiverCount      = [System.Int32]$largest.ReceiverCount
        TotalReceiverCount = [System.Int32]$total
        Percent            = [System.Math]::Round(100 * $largest.ReceiverCount / $total, 1)
        SiteCount          = [System.Int32]$largest.SiteCount
    }
}

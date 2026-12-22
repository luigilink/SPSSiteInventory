function Invoke-SPSWebReport {
    <#
        .SYNOPSIS
        Reads the webs of every site collection of the inventory, for the web report.

        .DESCRIPTION
        Opens each site collection that Get-SPSSiteInventory listed and reads its webs with Get-SPSWebInventory, so
        that the web report has a row for each web. A web application failure row of the inventory is not a site
        collection and is left out. A site collection whose webs cannot be read (it cannot be opened, or it is locked
        with NoAccess) is logged as a warning and does not stop the others. It gets a row for its root web, which
        says why the webs are missing (see Get-SPSWebFailureRow), so that it is not taken for a site collection without
        webs. A site collection whose rows do not match its SubWebCount in the inventory (the number of webs that the
        first pass counted) gets a warning too, so that a report that does not hold every web is never taken for a
        complete one.

        The pass is timed, like the assessment is. Each site collection is timed from the moment it is opened to the
        moment it is disposed of, and the log gets a line with its duration and its number of webs. The time of each web
        is in its row (ScanSeconds), and the log ends with the number of webs, the average time that a web took and the
        three slowest webs. A line for each web would put thousands of events in the Event Log of a farm with many webs.

        Returns Webs (the rows of all the site collections, with the one of each site collection whose webs could not be
        read), WebCount (the webs that were read, which the rows of the site collections that could not be read are not),
        SiteCollectionCount (the site collections that were read) and FailedSiteCollectionCount (the ones whose webs could
        not be read).

        Private because it is an implementation detail of the orchestrator.

        .PARAMETER Inventory
        The records of Get-SPSSiteInventory.

        .PARAMETER CustomFeatureId
        Ids of the features of the custom farm solutions (see Get-SPSWebInventory).

        .PARAMETER FullTrustFeatureId
        Ids of the features of the full-trust solutions (see Get-SPSWebInventory).

        .PARAMETER CustomFeatureCatalog
        Optional catalog of the custom features, from Get-SPSCustomFeatureCatalog (see Get-SPSWebInventory).

        .EXAMPLE
        Invoke-SPSWebReport -Inventory $inventory -CustomFeatureId $customFeatureId -CustomFeatureCatalog $catalog
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.Object[]]
        $Inventory,

        [Parameter()]
        [System.String[]]
        $CustomFeatureId = @(),

        [Parameter()]
        [System.String[]]
        $FullTrustFeatureId = @(),

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary]
        $CustomFeatureCatalog = $null
    )

    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $formatSeconds = {
        param ([System.Double]$Seconds)
        if ($Seconds -lt 10) {
            return '{0} s' -f $Seconds.ToString('0.##', $invariant)
        }
        return Format-SPSDuration -Seconds $Seconds
    }

    $siteCollection = @($Inventory | Where-Object { $null -ne $_ -and -not ($null -ne $_.PSObject.Properties['InventoryScope'] -and [System.String]$_.InventoryScope -eq 'WebApplication') })
    $siteTotal = $siteCollection.Count
    $siteIndex = 0
    $failedCount = 0
    $row = [System.Collections.Generic.List[System.Object]]::new()
    $readRow = [System.Collections.Generic.List[System.Object]]::new()

    try {
        foreach ($item in $siteCollection) {
            $siteIndex++
            $progressStatus = '{0}/{1}: {2}' -f $siteIndex, $siteTotal, $item.Url
            Write-Progress -Id 3 -Activity 'Reading the webs of the site collections' -Status $progressStatus -PercentComplete ([System.Int32](($siteIndex / $siteTotal) * 100))

            $site = $null
            $siteRow = @()
            $siteFailed = $false
            $siteWatch = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $site = Get-SPSite -Identity $item.Url -ErrorAction Stop
                if ($null -eq $site) {
                    throw "SharePoint did not return a site collection for '$($item.Url)'."
                }
                $siteRow = @(Get-SPSWebInventory -Site $site -CustomFeatureId $CustomFeatureId -FullTrustFeatureId $FullTrustFeatureId -CustomFeatureCatalog $CustomFeatureCatalog)
                foreach ($webRow in $siteRow) {
                    $row.Add($webRow)
                    $readRow.Add($webRow)
                }
            }
            catch {
                $siteFailed = $true
                $failedCount++
                $failure = ($_.Exception.Message -replace '\s+', ' ').Trim()
                $null = Add-SPSInventoryEvent -Message "The webs of '$($item.Url)' could not be read; continuing with the next site collection. $failure" -Level Warning
                # The site collection stays in the report, as a row of its own, so that it is not taken for one without webs.
                $row.Add((Get-SPSWebFailureRow -SiteUrl ([System.String]$item.Url) -Message $failure -Seconds $siteWatch.Elapsed.TotalSeconds))
            }
            finally {
                if ($null -ne $site) {
                    try {
                        $site.Dispose()
                    }
                    catch {
                        $null = Add-SPSInventoryEvent -Message "Could not dispose site collection '$($item.Url)': $($_.Exception.Message)" -Level Warning
                    }
                }
                $siteWatch.Stop()
                $siteSeconds = [System.Math]::Round($siteWatch.Elapsed.TotalSeconds, 1)
                Add-SPSInventoryEvent -Message ('Webs of site collection {0}/{1} read in {2} ({3} web(s)): {4}' -f $siteIndex, $siteTotal, (Format-SPSDuration -Seconds $siteSeconds), $siteRow.Count, $item.Url) -Level Information | Out-Host
            }

            if (-not $siteFailed -and $null -ne $item.PSObject.Properties['SubWebCount'] -and $null -ne $item.SubWebCount -and [System.Int32]$item.SubWebCount -ne $siteRow.Count) {
                $null = Add-SPSInventoryEvent -Message ("The web report has {0} web(s) for site collection '{1}', and the inventory counted {2} (SubWebCount). A web was added or removed between the two passes, or some webs could not be read; the warnings above say which." -f $siteRow.Count, $item.Url, $item.SubWebCount) -Level Warning
            }
        }
    }
    finally {
        Write-Progress -Id 3 -Activity 'Reading the webs of the site collections' -Completed
    }

    if ($readRow.Count -gt 0) {
        $slowest = @(
            $readRow |
                Sort-Object -Property @{ Expression = { $_.ScanSeconds }; Descending = $true }, @{ Expression = { $_.WebUrl } } |
                Select-Object -First 3 |
                ForEach-Object { '{0} ({1})' -f $_.WebUrl, (& $formatSeconds ([System.Double]$_.ScanSeconds)) }
        )
        $averageSeconds = ($readRow | Measure-Object -Property ScanSeconds -Average).Average
        Add-SPSInventoryEvent -Message ('{0} web(s) read in {1} site collection(s), {2} on average. The slowest: {3}.' -f $readRow.Count, ($siteTotal - $failedCount), (& $formatSeconds ([System.Double]$averageSeconds)), ($slowest -join ', ')) -Level Information | Out-Host
    }

    [PSCustomObject]@{
        Webs                      = $row.ToArray()
        WebCount                  = [System.Int32]$readRow.Count
        SiteCollectionCount       = [System.Int32]($siteTotal - $failedCount)
        FailedSiteCollectionCount = [System.Int32]$failedCount
    }
}

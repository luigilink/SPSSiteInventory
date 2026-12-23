function Get-SPSLightScanSummary {
    <#
        .SYNOPSIS
        Counts the site collections that the light profile applies to, and the content that they hold.

        .DESCRIPTION
        Before the site collections are read, the inventory has the size of each of them, so the log can say how
        many reach LightScan.AboveSizeGB and which share of the content they hold: the operator sees what a
        threshold does before the long part of the scan starts, and can move it. The rows that are not site
        collections (the web application rows, InventoryScope WebApplication) are not counted. A size that is not
        known counts as 0 GB in the totals, and is not light (see Test-SPSLightScanSite).

        The sizes and the share (LightSharePercent, from 0 to 100) are not rounded: the log rounds them for
        display, and a share worked out from rounded sizes is wrong when the sizes are small.

        Private because it is an implementation detail of the log of the orchestrator.

        .PARAMETER Inventory
        The records of the inventory, with their SizeGB.

        .PARAMETER Option
        The result of Get-SPSLightScanOption.

        .EXAMPLE
        Get-SPSLightScanSummary -Inventory $inventory -Option $option
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [AllowNull()]
        [System.Object[]]
        $Inventory,

        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [System.Object]
        $Option
    )

    $siteCount = 0
    $lightSiteCount = 0
    $totalGb = 0.0
    $lightGb = 0.0
    foreach ($item in @($Inventory)) {
        if ($null -eq $item) {
            continue
        }
        if ($null -ne $item.PSObject.Properties['InventoryScope'] -and [System.String]$item.InventoryScope -eq 'WebApplication') {
            continue
        }
        $siteCount++
        $size = 0.0
        if ($null -ne $item.SizeGB -and $item.SizeGB -isnot [System.Boolean]) {
            try {
                $size = [System.Double]$item.SizeGB
            }
            catch {
                $size = 0.0
            }
            if ([System.Double]::IsNaN($size) -or [System.Double]::IsInfinity($size)) {
                $size = 0.0
            }
        }
        $totalGb += $size
        if (Test-SPSLightScanSite -Option $Option -SizeGB $item.SizeGB) {
            $lightSiteCount++
            $lightGb += $size
        }
    }

    $lightSharePercent = 0.0
    if ($totalGb -gt 0) {
        $lightSharePercent = ($lightGb / $totalGb) * 100
    }

    [PSCustomObject]@{
        SiteCount = $siteCount
        LightSiteCount = $lightSiteCount
        TotalGB = $totalGb
        LightGB = $lightGb
        LightSharePercent = $lightSharePercent
    }
}

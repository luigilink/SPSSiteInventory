function Test-SPSLightScanSite {
    <#
        .SYNOPSIS
        Tells whether a site collection is read with the light profile.

        .DESCRIPTION
        A site collection is read with the light profile when the light scan is on (see Get-SPSLightScanOption) and
        its size, SizeGB of the inventory record, reaches LightScan.AboveSizeGB: a size equal to the setting is
        light, as the size from which a site is large (LargeSiteSizeGB) is. A size that is not known ($null, or not
        a number) is not light: a site collection is never read with less than the settings ask because its size
        could not be read.

        Private because it is an implementation detail of the assessment and of the log of the orchestrator, which
        share it so that the rule lives in one place.

        .PARAMETER Option
        The result of Get-SPSLightScanOption.

        .PARAMETER SizeGB
        The size of the site collection, in GB, as the inventory gives it.

        .EXAMPLE
        Test-SPSLightScanSite -Option $option -SizeGB $record.SizeGB
    #>
    [CmdletBinding()]
    [OutputType([System.Boolean])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [System.Object]
        $Option,

        [Parameter()]
        [AllowNull()]
        [System.Object]
        $SizeGB = $null
    )

    if ($null -eq $Option -or $Option.Enabled -ne $true -or $null -eq $SizeGB -or $SizeGB -is [System.Boolean]) {
        return $false
    }
    try {
        $size = [System.Double]$SizeGB
    }
    catch {
        return $false
    }
    # A size that is not a finite number is not a size that is known.
    if ([System.Double]::IsNaN($size) -or [System.Double]::IsInfinity($size)) {
        return $false
    }

    return ($size -ge [System.Double]$Option.AboveSizeGB)
}

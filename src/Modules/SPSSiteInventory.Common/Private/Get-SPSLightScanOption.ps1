function Get-SPSLightScanOption {
    <#
        .SYNOPSIS
        Reads and validates the LightScan section of the inventory settings.

        .DESCRIPTION
        On a very large farm (tens of terabytes) a few site collections hold most of the content, and the
        collectors that read the content of every library (the versions of the files, the checked-out files,
        the workbooks) take most of the time there. LightScan.AboveSizeGB is the size, in GB, from which a site
        collection is read with the light profile: the collectors that LightScan.Exclude names are skipped for
        it, in addition to those of Collectors.Exclude, and the other site collections are read as usual. The
        size is the one of the inventory (SizeGB), which is known before a site collection is read.

        There is no light profile by default, also when the section is missing or empty, and the scan is then
        the one of the earlier versions. A section that has a setting must be complete: a size without a list
        would skip nothing, and a list without a size would apply to no site collection or to all of them, and
        nobody would know. AboveSizeGB is a number greater than 0 (a string such as '500' is rejected instead of
        being coerced), and Exclude names at least one collector, with the names of Collectors.Exclude (see
        Get-SPSCollectorOption; the messages name LightScan.Exclude). A key other than those two is rejected:
        a misspelled setting would otherwise leave the light profile off, and nobody would know.

        The result tells what the scan and the reports need: Enabled, AboveSizeGB (a number, or $null when the
        light profile is off), Exclude (the names of the collectors to skip, in the order of the catalog), and
        NotCollected, Column and ScoredNotCollected, which are those of Get-SPSCollectorOption for that list: the
        signals that are not collected in a light site collection, the columns of the record that are left empty,
        and, when Scoring is given, the signals among them that have a weight in Scoring.Weights or are in
        Scoring.BlockingSignals (the score of a light site collection leaves them out).

        Private because it is an implementation detail of the settings loader, of the orchestrator and of the
        assessment, which share it so that the default and the validation live in one place.

        .PARAMETER Settings
        The LightScan section, or nothing when the settings file has none.

        .PARAMETER Scoring
        The Scoring section, to tell which skipped signals have a weight or are blocking. Optional.

        .EXAMPLE
        (Get-SPSLightScanOption -Settings @{ AboveSizeGB = 500; Exclude = @('FileVersionCount') }).Enabled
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
        $Scoring = $null
    )

    if ($null -eq $Settings -or $Settings.Count -eq 0) {
        return [PSCustomObject]@{
            Enabled = $false
            AboveSizeGB = $null
            Exclude = [System.String[]]@()
            NotCollected = [System.String[]]@()
            Column = [System.String[]]@()
            ScoredNotCollected = [System.String[]]@()
        }
    }

    $sizeValue = $null
    $excludeValue = $null
    foreach ($key in $Settings.Keys) {
        $keyName = [System.String]$key
        if ($keyName.Equals('AboveSizeGB', [System.StringComparison]::OrdinalIgnoreCase)) {
            $sizeValue = $Settings[$key]
        }
        elseif ($keyName.Equals('Exclude', [System.StringComparison]::OrdinalIgnoreCase)) {
            $excludeValue = $Settings[$key]
        }
        else {
            throw ('LightScan.{0} is not a setting of the LightScan section. The settings are AboveSizeGB and Exclude, for example AboveSizeGB = 500 and Exclude = @(''FileVersionCount'').' -f $keyName)
        }
    }

    if ($null -eq $sizeValue) {
        throw 'LightScan.AboveSizeGB is missing: it is the size, in GB, from which a site collection is read with the light profile, for example AboveSizeGB = 500.'
    }
    $isNumber = $sizeValue -is [System.Int32] -or $sizeValue -is [System.Int64] -or $sizeValue -is [System.Double] -or $sizeValue -is [System.Decimal] -or $sizeValue -is [System.Single]
    if (-not $isNumber -or [System.Double]::IsNaN([System.Double]$sizeValue) -or [System.Double]::IsInfinity([System.Double]$sizeValue) -or [System.Double]$sizeValue -le 0) {
        throw 'LightScan.AboveSizeGB must be a number greater than 0: the size, in GB, from which a site collection is read with the light profile, for example AboveSizeGB = 500.'
    }

    if ($null -eq $excludeValue -or @($excludeValue).Count -eq 0) {
        throw 'LightScan.Exclude must name at least one collector to skip for the site collections that reach AboveSizeGB, for example Exclude = @(''FileVersionCount'', ''CheckedOutFileCount'').'
    }
    $collector = Get-SPSCollectorOption -Settings @{ Exclude = $excludeValue } -Scoring $Scoring -SettingName 'LightScan.Exclude'

    [PSCustomObject]@{
        Enabled = $true
        AboveSizeGB = [System.Double]$sizeValue
        Exclude = $collector.Exclude
        NotCollected = $collector.NotCollected
        Column = $collector.Column
        ScoredNotCollected = $collector.ScoredNotCollected
    }
}

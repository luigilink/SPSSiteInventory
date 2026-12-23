function Get-SPSInventorySetting {
    <#
        .SYNOPSIS
        Loads and validates an SPSSiteInventory settings file (.psd1).

        .DESCRIPTION
        Reads a PowerShell data file (see inventory-settings.example.psd1) and returns it
        as a hashtable. The function fails fast with a clear message when the file is
        missing or when the mandatory Scoring section is absent, so the orchestrator does
        not run with an incomplete configuration. The optional SharePointAlerts section is
        validated too: it must be a hashtable and IncludeUserLogin must be $true or $false.
        So is the optional Scope section: IncludePersonalSites and IncludeSiteMasters must
        be $true or $false. And the optional Report section: HtmlSplitThreshold must be a
        whole number from 0 to 10000000 and HtmlRowsPerPage one from 50 to 5000. And the optional
        Scoring.Caps: it must be a hashtable, each cap a number greater than 0, and each one must
        name a signal of Scoring.Weights (a misspelled name would otherwise cap nothing, and nobody
        would know). And the optional top-level TargetMode, which must be 'SharePointOnline' (the
        default, also when the setting is missing) or 'SharePointOnPrem': the setting says whether
        the inventory prepares a migration to SharePoint Online or the modernization of the farm
        where it runs. A misspelled value is refused, because it would otherwise run as the default
        without anybody having chosen it. And the optional Collectors section: it must be a hashtable
        and its Exclude list must name collectors that can be skipped (an unknown name is rejected,
        and so are Workflow2010Count and InfoPathFormCount, which are mandatory). And the optional
        LightScan section: it must be a hashtable, AboveSizeGB must be a number greater than 0 and Exclude
        must name at least one collector that can be skipped, as Collectors.Exclude does; a section that has
        only one of the two, and a setting that is not one of them, are rejected, because the light profile
        would otherwise skip nothing without anybody knowing. And the optional
        EventReceivers section: it must be a hashtable and its IgnoreAssemblies list must name the
        assemblies whose event receivers are not counted (an empty entry, one made only of wildcards
        and one that is not a valid pattern are rejected). And the optional WebReport section: it must
        be a hashtable, its only setting is Enabled, and it must be $true or $false (a misspelled
        setting is rejected, because it would otherwise leave the web report off without anybody knowing).

        .PARAMETER Path
        Full path to the settings .psd1 file.

        .EXAMPLE
        $settings = Get-SPSInventorySetting -Path .\config\inventory-settings.psd1
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Hashtable])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $Path
    )

    if (-not (Test-Path -Path $Path)) {
        throw "Inventory settings file not found: '$Path'. Copy inventory-settings.example.psd1 and adjust it."
    }

    $settings = Import-PowerShellDataFile -Path $Path -ErrorAction Stop

    if (-not $settings.ContainsKey('Scoring')) {
        throw "Inventory settings file '$Path' is missing the mandatory 'Scoring' section."
    }

    if ($settings['Scoring'] -is [System.Collections.IDictionary]) {
        try {
            $null = Get-SPSScoringCap -Scoring $settings['Scoring']
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    if ($settings.ContainsKey('TargetMode')) {
        try {
            $null = Get-SPSTargetProfile -TargetMode $settings['TargetMode']
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    if ($settings.ContainsKey('SharePointAlerts')) {
        if ($settings['SharePointAlerts'] -isnot [System.Collections.IDictionary]) {
            throw "Inventory settings file '$Path': the 'SharePointAlerts' section must be a hashtable."
        }
        try {
            $null = Get-SPSSharePointAlertOption -Settings $settings['SharePointAlerts']
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    if ($settings.ContainsKey('Scope')) {
        if ($settings['Scope'] -isnot [System.Collections.IDictionary]) {
            throw "Inventory settings file '$Path': the 'Scope' section must be a hashtable."
        }
        try {
            $null = Get-SPSScopeOption -Settings $settings['Scope']
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    if ($settings.ContainsKey('Collectors')) {
        if ($settings['Collectors'] -isnot [System.Collections.IDictionary]) {
            throw "Inventory settings file '$Path': the 'Collectors' section must be a hashtable."
        }
        $collectorScoring = $null
        if ($settings['Scoring'] -is [System.Collections.IDictionary]) {
            $collectorScoring = $settings['Scoring']
        }
        try {
            $null = Get-SPSCollectorOption -Settings $settings['Collectors'] -Scoring $collectorScoring
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    if ($settings.ContainsKey('LightScan')) {
        if ($settings['LightScan'] -isnot [System.Collections.IDictionary]) {
            throw "Inventory settings file '$Path': the 'LightScan' section must be a hashtable."
        }
        $lightScanScoring = $null
        if ($settings['Scoring'] -is [System.Collections.IDictionary]) {
            $lightScanScoring = $settings['Scoring']
        }
        try {
            $null = Get-SPSLightScanOption -Settings $settings['LightScan'] -Scoring $lightScanScoring
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    if ($settings.ContainsKey('EventReceivers')) {
        if ($settings['EventReceivers'] -isnot [System.Collections.IDictionary]) {
            throw "Inventory settings file '$Path': the 'EventReceivers' section must be a hashtable."
        }
        try {
            $null = Get-SPSEventReceiverOption -Settings $settings['EventReceivers']
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    if ($settings.ContainsKey('WebReport')) {
        if ($settings['WebReport'] -isnot [System.Collections.IDictionary]) {
            throw "Inventory settings file '$Path': the 'WebReport' section must be a hashtable."
        }
        try {
            $null = Get-SPSWebReportOption -Settings $settings['WebReport']
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    if ($settings.ContainsKey('Report')) {
        if ($settings['Report'] -isnot [System.Collections.IDictionary]) {
            throw "Inventory settings file '$Path': the 'Report' section must be a hashtable."
        }
        try {
            $null = Get-SPSReportOption -Settings $settings['Report']
        }
        catch {
            throw "Inventory settings file '$Path': $($_.Exception.Message)"
        }
    }

    return $settings
}

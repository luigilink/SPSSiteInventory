<#
    .SYNOPSIS
    Inventories SharePoint Server site collections and scores their migration complexity.

    .DESCRIPTION
    Invoke-SPSSiteInventory is the entry point of the SPSSiteInventory toolkit. It:

    1. bootstraps logging and validates prerequisites;
    2. loads the SharePoint commands and the inventory settings;
    3. builds the farm-solution map (WSP -> full-trust code, features) to detect custom code and,
       with -ExportSolutionPackage or -SolutionPackagePath, inspects the WSP packages and
       matches them to the farm solutions;
    4. enumerates site collections (identity + volumetry);
    5. collects the customization signals of each site and reads the Business Connectivity
       Services (BCS) definitions, the Secure Store target applications and the profile property
       mappings of the farm; with WebReport.Enabled in the settings, it also reads the webs of
       every site collection, for the web report;
    6. scores each site from 1 (Simple) to 4 (Blocking) and assigns a migration wave; with
       TargetMode = 'SharePointOnPrem' in the settings, the same four categories read as
       Modern-ready, Light remediation, Rebuild (SPFx) and Blocked;
    7. exports the scored inventory to CSV, JSON and a self-contained HTML report, the
       farm-solution map to its own CSV and JSON, and the inspected packages and the webs
       (with WebReport.Enabled) to theirs, in the
       OutputFolder of the settings, or in a Reports folder next to this script when it is
       empty (the logs go to a Logs folder next to it). The folder is created when the run
       starts.

    The tool is read-only: it never modifies the farm. Run it on a farm server, as the
    farm account, in an elevated Windows PowerShell 5.1 session.

    .PARAMETER ConfigPath
    Path to the inventory settings .psd1 file. Defaults to
    .\config\inventory-settings.psd1 next to this script.

    .PARAMETER ExportSolutionPackage
    Optional switch. Saves the package (WSP) of every farm solution in a temporary folder of the
    account that runs the scan, with SolutionFile.SaveAs, inspects the packages as
    -SolutionPackagePath does, and removes the folder as soon as they are read, also after an
    error or Ctrl+C. None goes in the reports folder, which is the one that you zip and send: only
    what the inspection found is in the reports. If the process is killed, the window is closed or
    security software keeps a file open, the folder stays: the log gives its path when the scan
    saves the packages, a warning says at the end when the folder could not be removed, and you
    remove it by hand. A package that cannot be saved is a warning of the log, not the end of the
    scan. The code of the solutions is written to disk for a moment, which security software may
    notice. It can be combined with -SolutionPackagePath.

    .PARAMETER SolutionPackagePath
    Optional. WSP files, folders that hold some (their subfolders too) or folders of expanded
    packages, to inspect with Get-SPSSolutionPackageInfo: the strong name of every assembly, the
    features (also those of a solution that is not deployed), the receivers and the .NET
    framework. The packages are matched to the farm solutions, shown in the HTML report and
    written to their own CSV and JSON files. Use it for packages that you already have, or that
    you want to keep: save them from the farm in a folder that is not the reports folder, for
    example with
    Get-SPSolution | ForEach-Object { $_.SolutionFile.SaveAs((Join-Path 'D:\Packages' $_.Name)) }.
    -ExportSolutionPackage does it for you, in a temporary folder. A package that cannot be read
    is a warning of the log, not the end of the scan. Without either parameter, the scan ends by
    telling how to inspect the packages, when the farm has solutions.

    .EXAMPLE
    .\Invoke-SPSSiteInventory.ps1

    .EXAMPLE
    .\Invoke-SPSSiteInventory.ps1 -ConfigPath D:\Config\inventory-settings.psd1

    .EXAMPLE
    .\Invoke-SPSSiteInventory.ps1 -ExportSolutionPackage

    .EXAMPLE
    .\Invoke-SPSSiteInventory.ps1 -SolutionPackagePath D:\Packages
#>
#Requires -Version 5.1
[CmdletBinding()]
param
(
    [Parameter()]
    [System.String]
    $ConfigPath = (Join-Path -Path $PSScriptRoot -ChildPath 'config\inventory-settings.psd1'),

    [Parameter()]
    [System.String[]]
    $SolutionPackagePath,

    [Parameter()]
    [System.Management.Automation.SwitchParameter]
    $ExportSolutionPackage
)

$ErrorActionPreference = 'Stop'

$commonModule = Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'Modules\SPSSiteInventory.Common\SPSSiteInventory.Common.psd1') -Force -PassThru

$context = Initialize-SPSScript -ScriptName 'Invoke-SPSSiteInventory' -ScriptRoot $PSScriptRoot

try {
    # The run is timed as a whole and phase by phase: the log says how long each phase took, and the manifest has the durations.
    $scanStartedAt = Get-Date
    $scanWatch = [System.Diagnostics.Stopwatch]::StartNew()
    $phaseWatch = [System.Diagnostics.Stopwatch]::StartNew()
    $phaseTiming = [System.Collections.Generic.List[object]]::new()
    $endPhase = {
        param ([System.String]$Name, [System.String]$Detail = '')
        & $commonModule {
            param ($PhaseName, $Watch, $Rows, $PhaseDetail)
            Complete-SPSScanPhase -Name $PhaseName -Stopwatch $Watch -Timing $Rows -Detail $PhaseDetail
        } $Name $phaseWatch $phaseTiming $Detail
    }
    Add-SPSInventoryEvent -Message "SPSSiteInventory $($context.Version) started by $($context.CurrentUser) on $($context.ServerTarget)." -Level Information
    Add-SPSInventoryEvent -Message "Loading settings from '$ConfigPath'." -Level Information
    $settings = Get-SPSInventorySetting -Path $ConfigPath
    $targetProfile = & $commonModule {
        param ($TargetMode)
        Get-SPSTargetProfile -TargetMode $TargetMode
    } $(if ($settings.ContainsKey('TargetMode')) { $settings.TargetMode } else { 'SharePointOnline' })
    $targetMode = $targetProfile.TargetMode
    Add-SPSInventoryEvent -Message ("Target mode: {0} ({1})." -f $targetMode, $targetProfile.DisplayName) -Level Information
    $scoringCapText = & $commonModule {
        param ($Scoring)
        Format-SPSScoringCap -Cap (Get-SPSScoringCap -Scoring $Scoring)
    } $settings.Scoring
    if (-not [System.String]::IsNullOrEmpty($scoringCapText)) {
        Add-SPSInventoryEvent -Message ("Scoring caps: {0}. A capped signal adds no more than that to the score of a site collection." -f $scoringCapText) -Level Information
    }

    $collectorSettings = if ($settings.ContainsKey('Collectors')) {
        $settings.Collectors
    }
    else {
        @{}
    }
    $collectorOption = & $commonModule {
        param ($CollectorSettings, $Scoring)
        Get-SPSCollectorOption -Settings $CollectorSettings -Scoring $Scoring
    } $collectorSettings $settings.Scoring
    if ($collectorOption.NotCollected.Count -gt 0) {
        Add-SPSInventoryEvent -Message ("Skipped collectors (Collectors.Exclude): {0}. These signals are not collected: the reports show them as not collected, which is not the same as 0." -f ($collectorOption.NotCollected -join ', ')) -Level Information
        foreach ($skippedSignal in $collectorOption.ScoredNotCollected) {
            Add-SPSInventoryEvent -Message ("{0} is skipped by Collectors.Exclude, but it has a weight in Scoring.Weights or is in Scoring.BlockingSignals. It is not collected, so it adds nothing to the score and cannot block: the score of a site collection does not count it." -f $skippedSignal) -Level Warning
        }
    }

    $lightScanSettings = if ($settings.ContainsKey('LightScan')) {
        $settings.LightScan
    }
    else {
        @{}
    }
    $lightScanOption = & $commonModule {
        param ($LightScanSettings, $Scoring)
        Get-SPSLightScanOption -Settings $LightScanSettings -Scoring $Scoring
    } $lightScanSettings $settings.Scoring
    if ($lightScanOption.Enabled) {
        $lightScanSize = $lightScanOption.AboveSizeGB.ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture)
        Add-SPSInventoryEvent -Message ("Light profile (LightScan): the site collections of at least {0} GB are read without these collectors: {1}. These signals are not collected there: the reports show them as not collected, which is not the same as 0." -f $lightScanSize, ($lightScanOption.Exclude -join ', ')) -Level Information
        # A signal that Collectors.Exclude skips everywhere has been said already.
        foreach ($skippedSignal in @($lightScanOption.ScoredNotCollected | Where-Object { $collectorOption.NotCollected -notcontains $_ })) {
            Add-SPSInventoryEvent -Message ("{0} is skipped by LightScan.Exclude, but it has a weight in Scoring.Weights or is in Scoring.BlockingSignals. It is not collected in the site collections of at least {1} GB, so it adds nothing to the score of those site collections and cannot block them." -f $skippedSignal, $lightScanSize) -Level Warning
        }
    }

    $eventReceiverSettings = if ($settings.ContainsKey('EventReceivers')) {
        $settings.EventReceivers
    }
    else {
        @{}
    }
    $eventReceiverOption = & $commonModule {
        param ($EventReceiverSettings)
        Get-SPSEventReceiverOption -Settings $EventReceiverSettings
    } $eventReceiverSettings
    if ($eventReceiverOption.IgnoreAssemblies.Count -gt 0) {
        Add-SPSInventoryEvent -Message ("Ignored event receivers (EventReceivers.IgnoreAssemblies): {0}. The receivers of these assemblies are not counted in EventReceivers and not in the score; the event receivers report lists them as ignored." -f ($eventReceiverOption.IgnoreAssemblies -join ', ')) -Level Information
    }

    $webReportSettings = if ($settings.ContainsKey('WebReport')) {
        $settings.WebReport
    }
    else {
        @{}
    }
    $webReportOption = & $commonModule {
        param ($WebReportSettings)
        Get-SPSWebReportOption -Settings $WebReportSettings
    } $webReportSettings
    if ($webReportOption.Enabled) {
        Add-SPSInventoryEvent -Message 'Web report (WebReport.Enabled): after the assessment, the scan reads the webs of every site collection again, and the *-webs-* files have a row for each web. The scan takes longer on a farm with many webs.' -Level Information
    }

    # The folder is created now, so that one that cannot be created stops the run before the scan and not when the reports are written.
    $outputFolder = & $commonModule {
        param ($Folder, $Root)
        Resolve-SPSOutputFolder -OutputFolder $Folder -ScriptRoot $Root -Create
    } $settings['OutputFolder'] $PSScriptRoot
    Add-SPSInventoryEvent -Message ("Report folder: '{0}'{1}." -f $outputFolder.Path, $(if ($outputFolder.IsDefault) { ' (OutputFolder is empty: the Reports folder next to the script)' } else { '' })) -Level Information

    Import-SPSSharePointCommand
    & $endPhase 'Loading the settings and the SharePoint commands'

    Add-SPSInventoryEvent -Message 'Building farm-solution map.' -Level Information
    $solutionMapParams = @{ CustomSolutionPrefix = $settings.CustomSolutionPrefix }
    if ($settings.ContainsKey('AutoDetectCustomSolutions')) {
        $solutionMapParams['AutoDetectCustom'] = [bool]$settings.AutoDetectCustomSolutions
    }
    if ($settings.ContainsKey('KnownMicrosoftSolutionPrefix')) {
        $solutionMapParams['KnownMicrosoftPrefix'] = $settings.KnownMicrosoftSolutionPrefix
    }
    $solutionMap = Get-SPSFarmSolutionMap @solutionMapParams
    $customFeatureId = @($solutionMap | Where-Object { $_.IsCustom } | ForEach-Object { $_.FeatureIds } | Sort-Object -Unique)
    $fullTrustFeatureId = @($solutionMap | Where-Object { $_.IsFullTrustCode } | ForEach-Object { $_.FeatureIds } | Sort-Object -Unique)
    & $endPhase 'Building the farm-solution map' ('{0} solution(s), {1} feature(s) of custom solutions, {2} of full-trust code' -f @($solutionMap).Count, $customFeatureId.Count, $fullTrustFeatureId.Count)

    # The packages are read now, so that a wrong path shows before the scan, and a failure here must not stop the site report.
    $solutionPackages = @()
    $packagePath = @($SolutionPackagePath | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    # The packages that the scan saves from the farm go in a temporary folder, never in the reports folder (the one that is zipped and sent), and are removed as soon as they are read.
    $exportFolder = $null
    $packageFolderLeft = $null
    if ($ExportSolutionPackage) {
        $exportFolder = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('SPSSiteInventory-packages-' + [System.Guid]::NewGuid().ToString('N'))
    }
    try {
        $inspectPath = @($packagePath)
        $inspectLabel = @($packagePath | ForEach-Object { "'$_'" })
        if ($ExportSolutionPackage) {
            Add-SPSInventoryEvent -Message ("Saving the packages of the farm solutions in the temporary folder '{0}', to inspect them. The folder is removed as soon as they are read: if this run is stopped before that, remove it by hand." -f $exportFolder) -Level Information
            try {
                $packageExport = & $commonModule {
                    param ($Path)
                    Save-SPSFarmSolutionPackage -Path $Path
                } $exportFolder
                foreach ($exportFailure in @($packageExport.Failure)) {
                    Add-SPSInventoryEvent -Message ("The package of the farm solution '{0}' could not be saved: {1}" -f $exportFailure.Name, $exportFailure.Reason) -Level Warning
                }
                if ($packageExport.Requested -eq 0) {
                    Add-SPSInventoryEvent -Message 'The farm has no solution, so there is no package to save.' -Level Information
                }
                else {
                    Add-SPSInventoryEvent -Message ('{0} of {1} farm solution package(s) saved.' -f $packageExport.Saved, $packageExport.Requested) -Level Information
                }
                if ($packageExport.Saved -gt 0) {
                    $inspectPath += $exportFolder
                    $inspectLabel += 'the packages saved from the farm'
                }
            }
            catch {
                Add-SPSInventoryEvent -Message "The packages of the farm solutions could not be saved: $($_.Exception.Message)" -Level Warning
            }
        }
        if ($inspectPath.Count -gt 0) {
            Add-SPSInventoryEvent -Message ('Inspecting the solution packages in {0}.' -f ($inspectLabel -join ', ')) -Level Information
            try {
                $packageParams = @{ Path = $inspectPath; Recurse = $true; FarmSolutionMap = @($solutionMap) }
                if ($settings.ContainsKey('KnownMicrosoftSolutionPrefix')) {
                    $packageParams['KnownMicrosoftPrefix'] = $settings.KnownMicrosoftSolutionPrefix
                }
                $solutionPackages = @(Get-SPSSolutionPackageInfo @packageParams)
            }
            catch {
                Add-SPSInventoryEvent -Message "The solution package inspection failed: $($_.Exception.Message)" -Level Warning
            }
            # The package files are sent: the temporary folders of the scan are taken out of the text of the records, which quotes the path that an inspection could not read, before the log and the reports.
            & $commonModule {
                param ($Record, $Folder)
                Hide-SPSTemporaryPackagePath -Record $Record -Folder $Folder
            } $solutionPackages $exportFolder
            foreach ($solutionPackage in $solutionPackages) {
                if ($solutionPackage.Status -ne 'Inspected') {
                    Add-SPSInventoryEvent -Message ("Solution package '{0}' is {1}: {2}" -f $solutionPackage.PackageName, $solutionPackage.Status, $solutionPackage.Detail) -Level Warning
                }
            }
            Add-SPSInventoryEvent -Message ('{0} solution package(s) inspected: {1} custom, {2} with full-trust code, {3} not read in full.' -f $solutionPackages.Count, @($solutionPackages | Where-Object { $_.IsCustom }).Count, @($solutionPackages | Where-Object { $_.IsFullTrustCode }).Count, @($solutionPackages | Where-Object { $_.Status -ne 'Inspected' }).Count) -Level Information
        }
    }
    finally {
        if ($null -ne $exportFolder) {
            $removed = & $commonModule {
                param ($Path)
                Remove-SPSPackageWorkFolder -Path $Path
            } $exportFolder
            if (-not $removed) {
                $packageFolderLeft = $exportFolder
            }
        }
    }

    if ($ExportSolutionPackage -or $packagePath.Count -gt 0) {
        & $endPhase 'Inspecting the solution packages' ('{0} package(s)' -f $solutionPackages.Count)
    }

    Add-SPSInventoryEvent -Message 'Enumerating site collections.' -Level Information
    $templateParity = if ($settings.ContainsKey('TemplateParity')) {
        $settings.TemplateParity
    }
    else {
        @{}
    }
    $scopeSettings = if ($settings.ContainsKey('Scope')) {
        $settings.Scope
    }
    else {
        @{}
    }
    $scopeOption = & $commonModule {
        param ($ScopeSettings)
        Get-SPSScopeOption -Settings $ScopeSettings
    } $scopeSettings
    $reportSettings = if ($settings.ContainsKey('Report')) {
        $settings.Report
    }
    else {
        @{}
    }
    $reportOption = & $commonModule {
        param ($ReportSettings)
        Get-SPSReportOption -Settings $ReportSettings
    } $reportSettings
    $exclusion = @{ PersonalSites = 0; SiteMasters = 0 }
    $inventory = @(Get-SPSSiteInventory -WebApplicationUrl $settings.WebApplicationUrl -TemplateParity $templateParity -IncludePersonalSite:$scopeOption.IncludePersonalSites -IncludeSiteMaster:$scopeOption.IncludeSiteMasters -Exclusion $exclusion)
    & $endPhase 'Enumerating the site collections' ('{0} site collection(s)' -f @($inventory).Count)
    if ($exclusion.PersonalSites -gt 0 -or $exclusion.SiteMasters -gt 0) {
        $leftOut = @()
        $includeSetting = @()
        if ($exclusion.PersonalSites -gt 0) {
            $leftOut += '{0} personal site(s)' -f $exclusion.PersonalSites
            $includeSetting += 'Scope.IncludePersonalSites'
        }
        if ($exclusion.SiteMasters -gt 0) {
            $leftOut += '{0} site master(s)' -f $exclusion.SiteMasters
            $includeSetting += 'Scope.IncludeSiteMasters'
        }
        Add-SPSInventoryEvent -Message ('Left out {0}: they are not sites to migrate. Set {1} to $true in the settings to include them.' -f ($leftOut -join ' and '), ($includeSetting -join ' and ')) -Level Information
    }
    if ($targetMode -eq 'SharePointOnline' -and
        @($inventory | Where-Object { $_.HasFbaZone }).Count -gt 0 -and
        @($settings.Scoring.BlockingSignals) -notcontains 'HasFbaZone') {
        Add-SPSInventoryEvent -Message 'FBA is configured, but HasFbaZone is not in Scoring.BlockingSignals. Add it to your settings to classify FBA as a SharePoint Online migration blocker.' -Level Warning
    }
    if ($targetMode -eq 'SharePointOnline' -and
        @($inventory | Where-Object { $_.InventoryScope -ne 'WebApplication' -and $_.IsUnsupportedSiteTemplate }).Count -gt 0 -and
        @($settings.Scoring.BlockingSignals) -notcontains 'IsUnsupportedSiteTemplate') {
        Add-SPSInventoryEvent -Message 'Unsupported site templates were detected, but IsUnsupportedSiteTemplate is not in Scoring.BlockingSignals. Add it to classify unsupported templates as migration blockers.' -Level Warning
    }

    Add-SPSInventoryEvent -Message ("Discovered {0} site collection(s); collecting customization signals." -f @($inventory).Count) -Level Information
    if ($lightScanOption.Enabled) {
        # The sizes are known before any site collection is read, so the operator sees what the threshold does before the long part of the scan.
        $lightScanSummary = & $commonModule {
            param ($Inventory, $Option)
            Get-SPSLightScanSummary -Inventory $Inventory -Option $Option
        } @($inventory) $lightScanOption
        $lightScanShare = if ($lightScanSummary.TotalGB -gt 0) { [System.Math]::Round(($lightScanSummary.LightGB / $lightScanSummary.TotalGB) * 100, 1) } else { 0 }
        Add-SPSInventoryEvent -Message ("Light profile: {0} of {1} site collection(s) reach the size of LightScan.AboveSizeGB and are read without its collectors. They hold {2} GB of the {3} GB of the inventory ({4}%)." -f $lightScanSummary.LightSiteCount, $lightScanSummary.SiteCount, $lightScanSummary.LightGB.ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture), $lightScanSummary.TotalGB.ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture), ([System.Double]$lightScanShare).ToString('0.#', [System.Globalization.CultureInfo]::InvariantCulture)) -Level Information
    }
    $largeContentThresholds = if ($settings.ContainsKey('LargeContentThresholds')) {
        $settings.LargeContentThresholds
    }
    else {
        @{}
    }
    $permissionLevels = if ($settings.ContainsKey('PermissionLevels')) {
        $settings.PermissionLevels
    }
    else {
        @{}
    }
    $sharePointAlertSettings = if ($settings.ContainsKey('SharePointAlerts')) {
        $settings.SharePointAlerts
    }
    else {
        @{}
    }
    # The features of the custom solutions are named (title, solution) in the features that each site collection and each web activate; the packages fill what the farm does not give.
    $customFeatureCatalog = & $commonModule {
        param ($SolutionMap, $SolutionPackage)
        Get-SPSCustomFeatureCatalog -SolutionMap $SolutionMap -SolutionPackages $SolutionPackage
    } @($solutionMap) $solutionPackages
    $assessment = & $commonModule {
        param ($Inventory, $CustomFeatureId, $FullTrustFeatureId, $Scoring, $LargeContentThresholds, $PermissionLevels, $SharePointAlertSettings, $TargetMode, $SolutionPackage, $ExcludedCollector, $IgnoredEventReceiverAssembly, $CustomFeatureCatalog, $LightScan)
        # With inspected packages, each custom event receiver is matched to the solution that ships its assembly; without, the rows say that it was not checked.
        $solutionAssemblyIndex = $null
        if (@($SolutionPackage).Count -gt 0) {
            $solutionAssemblyIndex = Get-SPSSolutionAssemblyIndex -SolutionPackages $SolutionPackage
        }
        Invoke-SPSiteAssessment -Inventory $Inventory -CustomFeatureId $CustomFeatureId -FullTrustFeatureId $FullTrustFeatureId -Scoring $Scoring -LargeContentThresholds $LargeContentThresholds -PermissionLevels $PermissionLevels -SharePointAlertSettings $SharePointAlertSettings         -ExcludedCollector $ExcludedCollector -IgnoredEventReceiverAssembly $IgnoredEventReceiverAssembly -SolutionAssemblyIndex $solutionAssemblyIndex -TargetMode $TargetMode -CustomFeatureCatalog $CustomFeatureCatalog -LightScan $LightScan
    } $inventory $customFeatureId $fullTrustFeatureId $settings.Scoring $largeContentThresholds $permissionLevels $sharePointAlertSettings $targetMode $solutionPackages $collectorOption.Exclude $eventReceiverOption.IgnoreAssemblies $customFeatureCatalog $lightScanSettings
    & $endPhase 'Collecting the customization signals' ('{0} site collection(s)' -f @($assessment.SiteDuration).Count)
    $scored = @($assessment.Inventory)
    $contentTypes = @($assessment.ContentTypes)
    $managedMetadataLists = @($assessment.ManagedMetadataLists)
    $externalLists = @($assessment.ExternalLists)
    $sharePointAlerts = @($assessment.SharePointAlerts)
    $eventReceiverClasses = @($assessment.EventReceiverClasses)
    $customFarmFeatures = @($assessment.CustomFarmFeatures)
    # One assembly (an antivirus, a backup agent) can make most of the receivers of a farm and decide the score of the signal.
    # It is read from the totals by assembly, which the cap of the detail rows (200 groups for each site collection) does not change.
    $dominantReceiver = & $commonModule {
        param ($Row)
        Get-SPSEventReceiverDominance -Row $Row
    } @($assessment.EventReceiverAssemblyTotals)
    if ($null -ne $dominantReceiver) {
        Add-SPSInventoryEvent -Message ("One assembly, {0}, makes {1} of the {2} event receivers found ({3}%), on {4} site collection(s). The EventReceivers signal counts them, so the score of a site collection can say how many lists it has and not how much custom code. If it is an antivirus, a backup agent or another agent that is not business code, name it in EventReceivers.IgnoreAssemblies of the settings (for example '{0}'): its receivers are then left out of the score, and they stay in the event receivers report." -f $dominantReceiver.AssemblyName, $dominantReceiver.ReceiverCount, $dominantReceiver.TotalReceiverCount, $dominantReceiver.Percent.ToString([System.Globalization.CultureInfo]::InvariantCulture), $dominantReceiver.SiteCount) -Level Warning
    }
    $workflowAssociations = @($assessment.WorkflowAssociations)
    if ($targetMode -eq 'SharePointOnline' -and
        @($scored | Where-Object { $_.HasNoAccessLock }).Count -gt 0 -and
        @($settings.Scoring.BlockingSignals) -notcontains 'HasNoAccessLock' -and
        @($settings.Scoring.BlockingSignals) -notcontains 'IsLockedSite') {
        Add-SPSInventoryEvent -Message 'Site collections locked with NoAccess were detected, but HasNoAccessLock is not in Scoring.BlockingSignals. Add it to classify them as migration blockers: the migration tools cannot read them.' -Level Warning
    }
    if ($targetMode -eq 'SharePointOnline' -and
        @($scored | Where-Object { [int]$_.IrmEnabledListCount -gt 0 }).Count -gt 0 -and
        @($settings.Scoring.BlockingSignals) -notcontains 'IrmEnabledListCount') {
        Add-SPSInventoryEvent -Message 'IRM-enabled lists were detected, but IrmEnabledListCount is not in Scoring.BlockingSignals. Add it to classify IRM-protected lists as migration blockers.' -Level Warning
    }
    if ($targetMode -eq 'SharePointOnline' -and
        @($scored | Where-Object { [int]$_.ExternalListCount -gt 0 }).Count -gt 0 -and
        @($settings.Scoring.BlockingSignals) -notcontains 'ExternalListCount') {
        Add-SPSInventoryEvent -Message 'External lists were detected, but ExternalListCount is not in Scoring.BlockingSignals. Add it to classify external lists, which cannot be recreated in SharePoint Online because BCS is retired there, as migration blockers.' -Level Warning
    }
    $assessedSites = @($scored | Where-Object { $_.InventoryScope -ne 'WebApplication' -and $_.AssessmentStatus -ne 'Failed' })
    if ($assessedSites.Count -gt 0 -and
        @($assessedSites | Where-Object { [int]$_.CustomPermissionLevelCount -gt 0 }).Count -ge ($assessedSites.Count / 2)) {
        Add-SPSInventoryEvent -Message 'Half or more of the site collections report custom permission levels. SharePoint provisions levels such as View Only and Manage Hierarchy under localized names; add the names used on your farm to PermissionLevels.BuiltInNames.' -Level Warning
    }
    if (@($scored | Where-Object { $_.TemplateLanguageReviewRequired }).Count -gt 0) {
        Add-SPSInventoryEvent -Message 'Some site template languages require review. Check TemplateLanguage* fields in the report before planning migration waves.' -Level Warning
    }

    $waves = if ($settings.ContainsKey('MigrationWaves')) {
        @($settings.MigrationWaves)
    }
    else {
        @($targetProfile.MigrationWave)
    }
    $scored = @(Group-SPSMigrationWave -InputObject $scored -MigrationWaves $waves)
    & $endPhase 'Processing the assessment results'

    # The web report is opt-in: one row for each web of each site collection, in a pass of its own after the assessment.
    $webReport = $null
    if ($webReportOption.Enabled) {
        $webReport = & $commonModule {
            param ($Inventory, $CustomFeatureId, $FullTrustFeatureId, $CustomFeatureCatalog)
            Invoke-SPSWebReport -Inventory $Inventory -CustomFeatureId $CustomFeatureId -FullTrustFeatureId $FullTrustFeatureId -CustomFeatureCatalog $CustomFeatureCatalog
        } $inventory $customFeatureId $fullTrustFeatureId $customFeatureCatalog
        & $endPhase 'Reading the webs' ('{0} web(s) in {1} site collection(s)' -f $webReport.WebCount, $webReport.SiteCollectionCount)
    }

    # BCS definitions are farm-wide; a failure here must not stop the site report.
    Add-SPSInventoryEvent -Message 'Reading Business Connectivity Services definitions.' -Level Information
    $bcs = [PSCustomObject]@{ Applications = @(); Complete = $false; Warnings = @() }
    try {
        $bcs = Get-SPSBcsApplication -WebApplicationUrl $settings.WebApplicationUrl
    }
    catch {
        Add-SPSInventoryEvent -Message "The BCS inventory failed: $($_.Exception.Message)" -Level Warning
    }
    foreach ($bcsWarning in @($bcs.Warnings)) {
        Add-SPSInventoryEvent -Message $bcsWarning -Level Warning
    }
    & $endPhase 'Reading the Business Connectivity Services definitions'

    # Secure Store target applications are farm-wide too; a failure here must not stop the site report either.
    Add-SPSInventoryEvent -Message 'Reading Secure Store target applications.' -Level Information
    $secureStore = [PSCustomObject]@{ Applications = @(); Complete = $false; Warnings = @() }
    try {
        $secureStore = Get-SPSSecureStoreApplication -WebApplicationUrl $settings.WebApplicationUrl
    }
    catch {
        Add-SPSInventoryEvent -Message "The Secure Store inventory failed: $($_.Exception.Message)" -Level Warning
    }
    foreach ($secureStoreWarning in @($secureStore.Warnings)) {
        Add-SPSInventoryEvent -Message $secureStoreWarning -Level Warning
    }
    & $endPhase 'Reading the Secure Store target applications'

    # The profile property mappings of the User Profile service are farm-wide too; a failure here must not stop the site report either.
    Add-SPSInventoryEvent -Message 'Reading the profile property mappings.' -Level Information
    $profileMappings = [PSCustomObject]@{ Mappings = @(); Complete = $false; Warnings = @() }
    try {
        $profileMappings = Get-SPSProfilePropertyMapping -WebApplicationUrl $settings.WebApplicationUrl
    }
    catch {
        Add-SPSInventoryEvent -Message "The profile property mapping inventory failed: $($_.Exception.Message)" -Level Warning
    }
    foreach ($profileWarning in @($profileMappings.Warnings)) {
        Add-SPSInventoryEvent -Message $profileWarning -Level Warning
    }
    & $endPhase 'Reading the profile property mappings'

    if (@($sharePointAlerts | Where-Object { -not [string]::IsNullOrEmpty([string]$_.UserLoginName) }).Count -gt 0) {
        Add-SPSInventoryEvent -Message 'The SharePoint alerts files contain the login names of the alert owners, which are personal data. Set SharePointAlerts.IncludeUserLogin to $false in the settings to leave them out.' -Level Information
    }

    # The reports are written after this point, and the manifest is one of them, so its durations stop here: the time that the reports take is in the log only.
    $scanTiming = [PSCustomObject]@{
        StartedAt = $scanStartedAt.ToString('o')
        ScanSeconds = [System.Math]::Round($scanWatch.Elapsed.TotalSeconds, 1)
        Phase = @($phaseTiming.ToArray())
        Site = @($assessment.SiteDuration)
    }
    $solutionOutput = Export-SPSSolutionReport -InputObject @($solutionMap) -OutputFolder $outputFolder.Path -BaseName ('SPSSiteInventory-' + $settings.EnvName)
    # The package files and their section of the HTML report exist only when packages were inspected.
    $packageExportParams = @{}
    if ($solutionPackages.Count -gt 0) {
        $packageExportParams['SolutionPackages'] = @($solutionPackages)
    }
    # The web files exist only when the web report is on: a farm that did not ask for it gets no empty file.
    $webExportParams = @{}
    if ($null -ne $webReport) {
        $webExportParams['Webs'] = @($webReport.Webs)
    }
    $output = Export-SPSInventoryReport -InputObject @($scored) -OutputFolder $outputFolder.Path -BaseName ('SPSSiteInventory-' + $settings.EnvName) -EnvName $settings.EnvName -SolutionMap @($solutionMap) -ContentTypes $contentTypes -ManagedMetadataLists $managedMetadataLists -ExternalLists $externalLists -SharePointAlerts $sharePointAlerts -EventReceiverClasses $eventReceiverClasses -WorkflowAssociations $workflowAssociations -CustomFarmFeatures $customFarmFeatures -BcsApplications @($bcs.Applications) -BcsInventoryComplete ([bool]$bcs.Complete) -SecureStoreApplications @($secureStore.Applications) -SecureStoreInventoryComplete ([bool]$secureStore.Complete) -ProfilePropertyMappings @($profileMappings.Mappings) -ProfileInventoryComplete ([bool]$profileMappings.Complete) -SolutionJsonPath $solutionOutput.JsonPath -ExcludedPersonalSiteCount ([int]$exclusion.PersonalSites) -ExcludedSiteMasterCount ([int]$exclusion.SiteMasters) -HtmlSplitThreshold $reportOption.HtmlSplitThreshold -HtmlRowsPerPage $reportOption.HtmlRowsPerPage @webExportParams -TargetMode $targetMode -Timing $scanTiming @packageExportParams
    & $endPhase 'Writing the reports'

    Add-SPSInventoryEvent -Message "Inventory complete. CSV: $($output.CsvPath) | JSON: $($output.JsonPath) | HTML: $($output.HtmlPath)" -Level Information
    if (@($output.HtmlPagePaths).Count -gt 0) {
        Add-SPSInventoryEvent -Message "The HTML report has more than $($reportOption.HtmlSplitThreshold) site collections, so it is split: open $($output.HtmlPath), the entry page, which links to its $(@($output.HtmlPagePaths).Count) table page(s) in the same folder. Keep the pages together. Report.HtmlSplitThreshold in the settings changes this." -Level Information
    }
    Add-SPSInventoryEvent -Message "Report pack. Sites: $($output.SitesJsonPath) | Auth: $($output.AuthJsonPath) | Workflows: $($output.WorkflowsJsonPath) | Apps: $($output.AppsJsonPath) | Publishing: $($output.PublishingJsonPath) | Permissions: $($output.PermissionsJsonPath) | IRM/Locks: $($output.IrmLocksJsonPath) | Large content: $($output.LargeContentJsonPath) | Collaboration: $($output.CollaborationJsonPath) | Alerts: $($output.AlertsJsonPath) | Alerts CSV: $($output.AlertsCsvPath) | Manifest: $($output.ManifestJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "Farm-solution report. CSV: $($solutionOutput.CsvPath) | JSON: $($solutionOutput.JsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "Content-type report. CSV: $($output.ContentTypesCsvPath) | JSON: $($output.ContentTypesJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "Managed metadata report. CSV: $($output.ManagedMetadataCsvPath) | JSON: $($output.ManagedMetadataJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "External list report. CSV: $($output.ExternalListsCsvPath) | JSON: $($output.ExternalListsJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "SharePoint alerts report. CSV: $($output.SharePointAlertsCsvPath) | JSON: $($output.SharePointAlertsJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "BCS report. CSV: $($output.BcsCsvPath) | JSON: $($output.BcsJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "Secure Store report. CSV: $($output.SecureStoreCsvPath) | JSON: $($output.SecureStoreJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "Profile property mappings report. CSV: $($output.ProfileMappingsCsvPath) | JSON: $($output.ProfileMappingsJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "Event receiver report. CSV: $($output.EventReceiversCsvPath) | JSON: $($output.EventReceiversJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "Workflow association report. CSV: $($output.WorkflowAssociationsCsvPath) | JSON: $($output.WorkflowAssociationsJsonPath)" -Level Information
    Add-SPSInventoryEvent -Message "Custom farm feature report. CSV: $($output.CustomFarmFeaturesCsvPath) | JSON: $($output.CustomFarmFeaturesJsonPath)" -Level Information
    if ($null -ne $webReport) {
        Add-SPSInventoryEvent -Message "Web report. CSV: $($output.WebsCsvPath) | JSON: $($output.WebsJsonPath)" -Level Information
    }
    if ($solutionPackages.Count -gt 0) {
        Add-SPSInventoryEvent -Message "Solution package report. CSV: $($output.SolutionPackagesCsvPath) | Assemblies: $($output.SolutionAssembliesCsvPath) | JSON: $($output.SolutionPackagesJsonPath)" -Level Information
    }
    elseif (-not $ExportSolutionPackage -and $packagePath.Count -eq 0 -and @($solutionMap).Count -gt 0) {
        Add-SPSInventoryEvent -Message ('The farm-solution report only gives what SharePoint says about each solution. The WSP packages say more: the strong name of every assembly, the features of a solution that is not deployed, the receivers and the .NET framework. To inspect them, run this script again with -ExportSolutionPackage: it saves the packages of the farm solutions in a temporary folder, reads them and removes the folder as soon as they are read, so that none goes in the reports folder. To inspect packages that you already have, give their folder to -SolutionPackagePath, or use Get-SPSSolutionPackageInfo alone. See the wiki page "Inspecting WSP packages offline".') -Level Information
    }
    $scanSeconds = [System.Math]::Round($scanWatch.Elapsed.TotalSeconds, 1)
    Add-SPSInventoryEvent -Message (& $commonModule { param ($Rows, $Total) Format-SPSScanTiming -Phase $Rows -Seconds $Total } $phaseTiming.ToArray() $scanSeconds) -Level Information
}
catch {
    Add-SPSInventoryEvent -Message "Inventory failed: $($_.Exception.Message)" -Level Error
    throw
}
finally {
    if ($null -ne $packageFolderLeft) {
        Add-SPSInventoryEvent -Message ("The temporary folder '{0}' still holds the packages of the farm solutions, because it could not be removed. Remove it by hand." -f $packageFolderLeft) -Level Warning
    }
    Stop-Transcript | Out-Null
}

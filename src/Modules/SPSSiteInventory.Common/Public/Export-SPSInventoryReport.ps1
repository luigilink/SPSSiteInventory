function Export-SPSInventoryReport {
    <#
        .SYNOPSIS
        Exports the scored inventory and report-pack JSON artifacts.

        .DESCRIPTION
        Writes the consolidated inventory (site records plus any web-application
        enumeration failure records, including complexity category and score where
        available) to three files in the output folder (created when missing):

        - a CSV file for review in Excel;
        - a JSON file for downstream automation (for example feeding migration wave
          planning);
        - a self-contained HTML report (Aptos style, category summary box) for sharing
          with stakeholders without any external tooling.

        When managed metadata rows are supplied it also writes a per-list CSV and JSON
        file (`*-managedmetadata-*`) that follows the SMAT Managed Metadata Columns report.
        External list rows add `*-externallists-*` (SMAT External List report) and BCS
        application rows add `*-bcs-*` (SMAT BCS report), each as CSV and JSON. Secure Store
        target application rows add `*-securestore-*` (SMAT Secure Store report), as CSV and
        JSON too; they hold the contact e-mail address of each target application, which stays
        out of the HTML report. Profile property mapping rows add `*-profilemappings-*` (SMAT Custom
        Profile Property Mappings report), as CSV and JSON too. SharePoint alert rows (the "Alert Me" subscriptions of the
        users) add `*-sharepointalerts-*` (SMAT Alerts report), as CSV and JSON too. They are
        not the risk alerts below, and they hold the login names of the alert owners, so they
        stay out of the HTML report.

        Event receiver rows (one for each assembly and class of the custom event receivers that the
        EventReceivers signal counts, in each site collection, and of the ones that the settings ignore,
        marked Ignored) add `*-eventreceivers-*`, as CSV and JSON too, and an Event receivers section to
        the HTML report.

        Workflow association rows (one for each classic workflow association of a web, or of a list or
        library, that the Workflow2010 signals count) add `*-workflow-associations-*`, as CSV and JSON
        too, and a Workflow associations section to the HTML report.

        Custom farm feature rows (one for each feature of a custom farm solution that a site collection
        activates, for each scope, with the number of webs for a feature of Web scope) add
        `*-custom-farm-features-*`, as CSV and JSON too, and a Custom farm features section to the HTML report.

        The manifest counts the site collections that were read with the light profile (ScanProfile Light, see the
        LightScan section of the settings) in Summary.LightScanSiteCount, which is 0 when there are none. It counts
        the site collections whose SharePoint 2013 workflow signals were not collected because Workflow Manager could
        not be read (NotCollectedSignals names Workflow2013Count or Workflow2013RunningInstanceCount) in
        Summary.WorkflowManagerUnreadSiteCount, which is 0 when there are none.

        Web rows (one for each web of each site collection, from Invoke-SPSWebReport) add `*-webs-*`, as CSV
        and JSON, and nothing to the HTML report, which stays light.

        Solution package rows (from Get-SPSSolutionPackageInfo, on the packages saved from the farm)
        add the `*-solution-packages-*` and `*-solution-assemblies-*` CSV files and the
        `*-solution-packages-*` JSON file, which Export-SPSSolutionPackageReport writes, and a
        Solution packages section to the HTML report.

        Also writes a modular JSON report pack and a manifest file so downstream
        automation and dashboards can consume focused datasets without parsing one
        large payload:

        - `*-sites-*.json`
        - `*-auth-*.json`
        - `*-workflows-*.json`
        - `*-apps-*.json`
        - `*-publishing-*.json`
        - `*-permissions-*.json`
        - `*-irm-locks-*.json`
        - `*-large-content-*.json`
        - `*-collaboration-*.json`
        - `*-alerts-*.json` (also written as `*-alerts-*.csv` for Excel)
        - `*-manifest-*.json`

        Every alert carries its severity, an explanation and a remediation hint taken from
        the alert catalog, so the alerts files and the HTML alerts section tell the reader
        what to do next.

        Returns a PSCustomObject with the output paths.

        .PARAMETER InputObject
        The scored inventory records to export.

        .PARAMETER OutputFolder
        Folder where the CSV, JSON and HTML files are written.

        .PARAMETER BaseName
        Base file name (without extension). Defaults to 'SPSSiteInventory'. A timestamp
        is appended to keep successive runs side by side.

        .PARAMETER EnvName
        Optional environment identifier shown in the HTML report header (for example
        'PROD').

        .PARAMETER SolutionMap
        Optional farm-solution (WSP) records (from Get-SPSFarmSolutionMap). When provided,
        the HTML report includes a "Farm solutions (WSP)" section.

        .PARAMETER ContentTypes
        Optional content-type definitions and list bindings collected with the site
        signals. When supplied, adds a content-type HTML section and dedicated
        -contenttypes CSV/JSON files, including valid empty reports.

        .PARAMETER ManagedMetadataLists
        Optional per-list managed metadata rows collected with the site signals (one row
        per list with managed metadata columns). When supplied, adds a managed metadata
        HTML section and dedicated -managedmetadata CSV/JSON files, including valid empty
        reports.

        .PARAMETER ExternalLists
        Optional per-list external list rows collected with the site signals (one row per
        list backed by a Business Connectivity Services external content type). When
        supplied, adds an external list HTML section and dedicated -externallists
        CSV/JSON files, including valid empty reports.

        .PARAMETER SharePointAlerts
        Optional per-alert rows collected with the site signals (the "Alert Me"
        subscriptions of the users, one row per alert). When supplied, adds dedicated
        -sharepointalerts CSV/JSON files, including valid empty reports. The rows include
        the login name of the alert owner, which is personal data.

        .PARAMETER BcsApplications
        Optional Business Connectivity Services LOB system rows from Get-SPSBcsApplication.
        When supplied, adds a BCS HTML section and dedicated -bcs CSV/JSON files, including
        valid empty reports.

        .PARAMETER BcsInventoryComplete
        Whether the BCS inventory could be read in full. Defaults to true. When false, the
        BCS section, the manifest and the alerts say that BCS applications may be missing.

        .PARAMETER SecureStoreApplications
        Optional Secure Store target application rows from Get-SPSSecureStoreApplication.
        When supplied, adds a Secure Store HTML section and dedicated -securestore CSV/JSON
        files, including valid empty reports. The rows include the contact e-mail address
        of each target application, which is personal data; the HTML section leaves it out.

        .PARAMETER SecureStoreInventoryComplete
        Whether the Secure Store inventory could be read in full. Defaults to true. When
        false, the Secure Store section, the manifest and the alerts say that Secure Store
        applications may be missing.

        .PARAMETER ProfilePropertyMappings
        Optional profile property mapping rows from Get-SPSProfilePropertyMapping. When supplied, adds a
        profile property mapping HTML section and dedicated -profilemappings CSV/JSON files, including
        valid empty reports.

        .PARAMETER ProfileInventoryComplete
        Whether the profile property mappings could be read in full. Defaults to true. When false, the
        profile property mapping section, the manifest and the alerts say that mappings may be missing.

        .PARAMETER EventReceiverClasses
        Optional event receiver rows, from the EventReceiverClasses of Get-SPSSiteCustomization: the
        assembly and the class of the custom event receivers of each site collection, how many receivers
        and lists there are, the event types, the first list, and the solution that ships the assembly
        when the packages were inspected. A row whose Ignored is true is one of an assembly that the
        settings ignore (EventReceivers.IgnoreAssemblies): the signal does not count it. When supplied, adds
        an Event receivers HTML section (when there is at least one row) and dedicated -eventreceivers
        CSV/JSON files, including valid empty reports.

        .PARAMETER WorkflowAssociations
        Optional workflow association rows, from the WorkflowAssociations of Get-SPSSiteCustomization: the
        web, the list or library, the name of the workflow, whether the association is counted in
        Workflow2010Count (a previous version of a workflow is not) and its running instances, in each site
        collection. When supplied, adds a Workflow associations HTML section (when there is at least one
        row) and dedicated -workflow-associations CSV/JSON files, including valid empty reports.

        .PARAMETER CustomFarmFeatures
        Optional custom farm feature rows, from the CustomFarmFeatures of Invoke-SPSiteAssessment: the site
        collection, the id, the name, the title and the scope of each feature that it activates, the farm solution
        that ships it, whether that solution is full-trust code, the number of activations (the webs, for a feature
        of Web scope) and the first web. When supplied, adds a Custom farm features HTML section (when there is at
        least one row) and dedicated -custom-farm-features CSV/JSON files, including valid empty reports.

        .PARAMETER Webs
        Optional web rows, from the Webs of Invoke-SPSWebReport (see Get-SPSWebInventory): one row for each web of
        each site collection, with its URL, its title, its depth and its parent, its template and language,
        whether it has unique permissions, the date of its last item, its lists and libraries, and the custom
        farm features that it activates. When supplied, writes the -webs CSV and JSON files, including valid empty
        reports, and the manifest lists them (Files.WebsCsv and Files.WebsJson) and counts the rows
        (Summary.WebCount). The HTML report is not changed. Without it, no web file is written and the manifest has
        $null for the three.

        .PARAMETER Timing
        Optional durations of the scan, from the orchestrator: StartedAt, ScanSeconds (from the start of the
        run to the moment the first report is written, so without the time that the reports take), Phase (the name
        and the seconds of each phase) and Site (the URL, the seconds and the assessment status of each site
        collection, from the SiteDuration of the assessment). The manifest gets it as Timing, as it is given.
        Without it, Timing is null in the manifest.

        .PARAMETER SolutionJsonPath
        Optional path to the solutions JSON report generated by Export-SPSSolutionReport.
        When provided, this path is referenced from the report-pack manifest.

        .PARAMETER SolutionPackages
        Optional WSP package records from Get-SPSSolutionPackageInfo, which matches them to the
        farm solutions when it is given the farm-solution map. When at least one is supplied, the
        HTML report gains a Solution packages section (and names the farm solutions that no
        inspected package matches), the three package files are written with
        Export-SPSSolutionPackageReport, and the manifest lists them (Files.SolutionPackagesCsv,
        Files.SolutionAssembliesCsv and Files.SolutionPackagesJson) and counts the packages and
        those that are not read in full (Summary.SolutionPackageCount and
        Summary.SolutionPackageIssueCount). Without it, those manifest values are null and no
        file or section is added.

        .PARAMETER ExcludedPersonalSiteCount
        Number of personal sites that the scan left out (Scope.IncludePersonalSites). Shown in
        the HTML summary when above 0 and written to the manifest as ExcludedPersonalSites.

        .PARAMETER ExcludedSiteMasterCount
        Number of site masters that the scan left out (Scope.IncludeSiteMasters). Shown in
        the HTML summary when above 0 and written to the manifest as ExcludedSiteMasters.

        .PARAMETER HtmlSplitThreshold
        The number of site collections above which the HTML report is split in several pages: an
        entry page (the file named after the other reports) and the table of the site collections
        on pages of its own, in the same folder. A smaller farm gets one file. Defaults to 3000;
        0 never splits. The pages are listed in the manifest (Files.InventoryHtmlPages) and
        their paths are returned as HtmlPagePaths.

        .PARAMETER HtmlRowsPerPage
        The number of site collections that a table page of a split HTML report holds at most,
        from 50 to 5000. Defaults to 500.

        .PARAMETER TargetMode
        SharePointOnline (the default) or SharePointOnPrem, from the TargetMode setting. The HTML
        report uses it for the names of the categories and the framing (and, for SharePointOnPrem,
        for the Modern experience readiness section), the alerts files and the HTML report use the
        alert catalog of the mode, and the manifest records it (Summary.TargetMode). Any other value
        is rejected before a file is written.

        .EXAMPLE
        Export-SPSInventoryReport -InputObject $scored -OutputFolder C:\Inventory
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.Object[]]
        $InputObject,

        [Parameter(Mandatory = $true)]
        [System.String]
        $OutputFolder,

        [Parameter()]
        [System.String]
        $BaseName = 'SPSSiteInventory',

        [Parameter()]
        [System.String]
        $EnvName = '',

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [System.Object[]]
        $SolutionMap = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $ContentTypes = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $ManagedMetadataLists = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $ExternalLists = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $SharePointAlerts = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $BcsApplications = @(),

        [Parameter()]
        [System.Boolean]
        $BcsInventoryComplete = $true,

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $SecureStoreApplications = @(),

        [Parameter()]
        [System.Boolean]
        $SecureStoreInventoryComplete = $true,

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $ProfilePropertyMappings = @(),

        [Parameter()]
        [System.Boolean]
        $ProfileInventoryComplete = $true,

        [Parameter()]
        [System.String]
        $SolutionJsonPath = '',

        [Parameter()]
        [System.Int32]
        $ExcludedPersonalSiteCount = 0,

        [Parameter()]
        [System.Int32]
        $ExcludedSiteMasterCount = 0,

        [Parameter()]
        [ValidateRange(0, 10000000)]
        [System.Int32]
        $HtmlSplitThreshold = 3000,

        [Parameter()]
        [ValidateRange(50, 5000)]
        [System.Int32]
        $HtmlRowsPerPage = 500,

        [Parameter()]
        [System.String]
        $TargetMode = 'SharePointOnline',

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [System.Object[]]
        $SolutionPackages = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $EventReceiverClasses = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $WorkflowAssociations = @(),

        [Parameter()]
        [AllowNull()]
        [System.Object]
        $Timing = $null,

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $CustomFarmFeatures = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $Webs = @()
    )

    # Fail before any file is written when the mode is not one of the two.
    $targetProfile = Get-SPSTargetProfile -TargetMode $TargetMode

    if (-not (Test-Path -Path $OutputFolder)) {
        $null = New-Item -Path $OutputFolder -ItemType Directory -Force
    }

    $timestamp = Get-Date -Format 'yyyyMMdd-HHmm'
    $csvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-{1}.csv' -f $BaseName, $timestamp)
    $jsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-{1}.json' -f $BaseName, $timestamp)
    $htmlPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-{1}.html' -f $BaseName, $timestamp)
    $sitesJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-sites-{1}.json' -f $BaseName, $timestamp)
    $authJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-auth-{1}.json' -f $BaseName, $timestamp)
    $workflowsJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-workflows-{1}.json' -f $BaseName, $timestamp)
    $appsJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-apps-{1}.json' -f $BaseName, $timestamp)
    $publishingJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-publishing-{1}.json' -f $BaseName, $timestamp)
    $permissionsJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-permissions-{1}.json' -f $BaseName, $timestamp)
    $irmLocksJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-irm-locks-{1}.json' -f $BaseName, $timestamp)
    $largeContentJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-large-content-{1}.json' -f $BaseName, $timestamp)
    $collaborationJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-collaboration-{1}.json' -f $BaseName, $timestamp)
    $alertsJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-alerts-{1}.json' -f $BaseName, $timestamp)
    $alertsCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-alerts-{1}.csv' -f $BaseName, $timestamp)
    $manifestJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-manifest-{1}.json' -f $BaseName, $timestamp)

    $InputObject | ConvertTo-SPSCsvSafeRecord | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8
    ConvertTo-Json -InputObject @($InputObject) -Depth 6 | Set-Content -Path $jsonPath -Encoding UTF8

    $records = @($InputObject)
    $siteRecords = @($records | Where-Object { $_.InventoryScope -ne 'WebApplication' })
    $authRecords = @(
        foreach ($group in ($records | Where-Object { $_.AuthenticationZones } | Group-Object -Property WebAppUrl, AuthenticationZones)) {
            $first = $group.Group[0]
            [PSCustomObject]@{
                WebAppUrl = $first.WebAppUrl
                AuthenticationModes = $first.AuthenticationModes
                AuthenticationZones = $first.AuthenticationZones
                FbaMembershipProviders = $first.FbaMembershipProviders
                FbaRoleProviders = $first.FbaRoleProviders
                HasFbaZone = $first.HasFbaZone
                AuthenticationReviewRequired = $first.AuthenticationReviewRequired
                SiteCollectionCount = @($group.Group | Where-Object { $_.InventoryScope -ne 'WebApplication' }).Count
            }
        }
    )
    $workflowRecords = @(
        foreach ($record in $siteRecords) {
            [PSCustomObject]@{
                Url = $record.Url
                WebApp = $record.WebApp
                AssessmentStatus = $record.AssessmentStatus
                NotCollectedSignals = $record.NotCollectedSignals
                Category = $record.Category
                Workflow2010Count = $record.Workflow2010Count
                Workflow2010RunningInstanceCount = $record.Workflow2010RunningInstanceCount
                Workflow2010Examples = $record.Workflow2010Examples
                Workflow2013Count = $record.Workflow2013Count
                Workflow2013RunningInstanceCount = $record.Workflow2013RunningInstanceCount
                IsUnsupportedSiteTemplate = $record.IsUnsupportedSiteTemplate
                TemplateCompatibility = $record.TemplateCompatibility
                TemplateLanguageLcid = $record.TemplateLanguageLcid
                TemplateLanguageTag = $record.TemplateLanguageTag
                TemplateLanguageReviewRequired = $record.TemplateLanguageReviewRequired
            }
        }
    )
    $irmLockRecords = @(
        foreach ($record in $siteRecords) {
            [PSCustomObject]@{
                Url = $record.Url
                WebApp = $record.WebApp
                AssessmentStatus = $record.AssessmentStatus
                SiteLockState = $record.SiteLockState
                IsLockedSite = $record.IsLockedSite
                HasNoAccessLock = $record.HasNoAccessLock
                IrmEnabledListCount = $record.IrmEnabledListCount
            }
        }
    )
    $appRecords = @(
        foreach ($record in $siteRecords) {
            [PSCustomObject]@{
                Url = $record.Url
                WebApp = $record.WebApp
                AssessmentStatus = $record.AssessmentStatus
                Category = $record.Category
                AppInstanceCount = $record.AppInstanceCount
                AppWebCount = $record.AppWebCount
                AppInstanceExamples = $record.AppInstanceExamples
            }
        }
    )
    $publishingRecords = @(
        foreach ($record in $siteRecords) {
            [PSCustomObject]@{
                Url = $record.Url
                WebApp = $record.WebApp
                AssessmentStatus = $record.AssessmentStatus
                LowerBoundSignals = $record.LowerBoundSignals
                Category = $record.Category
                PublishingInfrastructureEnabled = $record.PublishingInfrastructureEnabled
                PublishingWebCount = $record.PublishingWebCount
                PublishingPageCount = $record.PublishingPageCount
                PublishingPageLayoutCount = $record.PublishingPageLayoutCount
                PublishingPageLayoutExamples = $record.PublishingPageLayoutExamples
                CustomizedPageCount = $record.CustomizedPageCount
                CustomizedPageExamples = $record.CustomizedPageExamples
            }
        }
    )
    # Includes web application failure rows: they retain the policy values read for that application.
    $permissionRecords = @(
        foreach ($record in $records) {
            [PSCustomObject]@{
                InventoryScope = $record.InventoryScope
                Url = $record.Url
                WebApp = $record.WebApp
                WebAppUrl = $record.WebAppUrl
                AssessmentStatus = $record.AssessmentStatus
                LowerBoundSignals = $record.LowerBoundSignals
                NotCollectedSignals = $record.NotCollectedSignals
                Category = $record.Category
                BrowserFileHandling = $record.BrowserFileHandling
                WebAppPolicyCount = $record.WebAppPolicyCount
                WebAppPolicyExamples = $record.WebAppPolicyExamples
                CustomPermissionLevelCount = $record.CustomPermissionLevelCount
                CustomPermissionLevelExamples = $record.CustomPermissionLevelExamples
                EmailEnabledListCount = $record.EmailEnabledListCount
                EmailEnabledListExamples = $record.EmailEnabledListExamples
                HtmlFileCount = $record.HtmlFileCount
                HtmlFileExamples = $record.HtmlFileExamples
            }
        }
    )
    $largeContentRecords = @(
        foreach ($record in $siteRecords) {
            [PSCustomObject]@{
                Url = $record.Url
                WebApp = $record.WebApp
                AssessmentStatus = $record.AssessmentStatus
                LowerBoundSignals = $record.LowerBoundSignals
                NotCollectedSignals = $record.NotCollectedSignals
                IsLargeSite = $record.IsLargeSite
                LargeListCount = $record.LargeListCount
                LargeListExamples = $record.LargeListExamples
                LargeListViewCount = $record.LargeListViewCount
                LargeListViewExamples = $record.LargeListViewExamples
                CheckedOutFileCount = $record.CheckedOutFileCount
                CheckedOutFileExamples = $record.CheckedOutFileExamples
                FileVersionCount = $record.FileVersionCount
                FileVersionExamples = $record.FileVersionExamples
                LargeExcelFileCount = $record.LargeExcelFileCount
                LargeExcelFileExamples = $record.LargeExcelFileExamples
            }
        }
    )
    $collaborationRecords = @(
        foreach ($record in $siteRecords) {
            [PSCustomObject]@{
                Url = $record.Url
                WebApp = $record.WebApp
                AssessmentStatus = $record.AssessmentStatus
                LowerBoundSignals = $record.LowerBoundSignals
                NotCollectedSignals = $record.NotCollectedSignals
                Category = $record.Category
                AudienceTargetedListCount = $record.AudienceTargetedListCount
                AudienceTargetedItemCount = $record.AudienceTargetedItemCount
                AudienceTargetedExamples = $record.AudienceTargetedExamples
                SiteNotebookCount = $record.SiteNotebookCount
                SiteNotebookExamples = $record.SiteNotebookExamples
                CustomizedProfilePageCount = $record.CustomizedProfilePageCount
                CustomizedProfilePageExamples = $record.CustomizedProfilePageExamples
            }
        }
    )

    $alertParams = @{ InputObject = @($records); TargetMode = $targetProfile.TargetMode }
    if ($PSBoundParameters.ContainsKey('BcsApplications')) {
        $alertParams['BcsApplication'] = @($BcsApplications)
        $alertParams['BcsInventoryComplete'] = $BcsInventoryComplete
    }
    if ($PSBoundParameters.ContainsKey('SecureStoreApplications')) {
        $alertParams['SecureStoreApplication'] = @($SecureStoreApplications)
        $alertParams['SecureStoreInventoryComplete'] = $SecureStoreInventoryComplete
    }
    if ($PSBoundParameters.ContainsKey('ProfilePropertyMappings')) {
        $alertParams['ProfilePropertyMapping'] = @($ProfilePropertyMappings)
        $alertParams['ProfileInventoryComplete'] = $ProfileInventoryComplete
    }
    $alerts = @(Get-SPSInventoryAlert @alertParams)

    ConvertTo-Json -InputObject @($records) -Depth 6 | Set-Content -Path $sitesJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($authRecords) -Depth 6 | Set-Content -Path $authJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($workflowRecords) -Depth 6 | Set-Content -Path $workflowsJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($appRecords) -Depth 6 | Set-Content -Path $appsJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($publishingRecords) -Depth 6 | Set-Content -Path $publishingJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($permissionRecords) -Depth 6 | Set-Content -Path $permissionsJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($irmLockRecords) -Depth 6 | Set-Content -Path $irmLocksJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($largeContentRecords) -Depth 6 | Set-Content -Path $largeContentJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($collaborationRecords) -Depth 6 | Set-Content -Path $collaborationJsonPath -Encoding UTF8
    ConvertTo-Json -InputObject @($alerts) -Depth 6 | Set-Content -Path $alertsJsonPath -Encoding UTF8
    $alertColumns = @('AlertType', 'Severity', 'Url', 'Value', 'Message', 'Remediation', 'Reference')
    if ($alerts.Count -gt 0) {
        $alerts | Select-Object -Property $alertColumns |
            ConvertTo-SPSCsvSafeRecord |
            Export-Csv -Path $alertsCsvPath -NoTypeInformation -Encoding UTF8
    }
    else {
        Set-Content -Path $alertsCsvPath -Value ('"' + ($alertColumns -join '","') + '"') -Encoding UTF8
    }

    $htmlParams = @{
        InputObject = @($InputObject)
        EnvName = $EnvName
        SolutionMap = @($SolutionMap)
        Alert = @($alerts)
        ExcludedPersonalSiteCount = $ExcludedPersonalSiteCount
        ExcludedSiteMasterCount = $ExcludedSiteMasterCount
        TargetMode = $targetProfile.TargetMode
    }
    $contentTypesCsvPath = $null
    $contentTypesJsonPath = $null
    if ($PSBoundParameters.ContainsKey('ContentTypes')) {
        $htmlParams['ContentTypes'] = @($ContentTypes)
        $contentTypesCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-contenttypes-{1}.csv' -f $BaseName, $timestamp)
        $contentTypesJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-contenttypes-{1}.json' -f $BaseName, $timestamp)
        $columns = @(
            'SiteUrl', 'WebUrl', 'Scope', 'ListTitle', 'ListUrl', 'ContentTypeId', 'Name',
            'Group', 'ParentContentTypeId', 'FieldCount', 'FieldTypes',
            'DocumentTemplateUrl', 'Hidden', 'ReadOnly', 'Sealed'
        )
        if ($ContentTypes.Count -gt 0) {
            $ContentTypes | Select-Object -Property $columns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $contentTypesCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $contentTypesCsvPath -Value ('"' + ($columns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($ContentTypes) -Depth 6 |
            Set-Content -Path $contentTypesJsonPath -Encoding UTF8
    }

    $managedMetadataCsvPath = $null
    $managedMetadataJsonPath = $null
    if ($PSBoundParameters.ContainsKey('ManagedMetadataLists')) {
        $htmlParams['ManagedMetadataLists'] = @($ManagedMetadataLists)
        $managedMetadataCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-managedmetadata-{1}.csv' -f $BaseName, $timestamp)
        $managedMetadataJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-managedmetadata-{1}.json' -f $BaseName, $timestamp)
        $managedMetadataColumns = @(
            'SiteUrl', 'WebUrl', 'ListTitle', 'ListUrl', 'ListTemplate', 'ListType',
            'ListItemCount', 'ItemLastModifiedDate', 'ManagedMetadataColumnCount',
            'ManagedMetadataColumns', 'TermSetIds'
        )
        if ($ManagedMetadataLists.Count -gt 0) {
            $ManagedMetadataLists | Select-Object -Property $managedMetadataColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $managedMetadataCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $managedMetadataCsvPath -Value ('"' + ($managedMetadataColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($ManagedMetadataLists) -Depth 6 |
            Set-Content -Path $managedMetadataJsonPath -Encoding UTF8
    }

    $externalListsCsvPath = $null
    $externalListsJsonPath = $null
    if ($PSBoundParameters.ContainsKey('ExternalLists')) {
        $htmlParams['ExternalLists'] = @($ExternalLists)
        $externalListsCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-externallists-{1}.csv' -f $BaseName, $timestamp)
        $externalListsJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-externallists-{1}.json' -f $BaseName, $timestamp)
        $externalListColumns = @(
            'SiteUrl', 'WebUrl', 'ListTitle', 'ListUrl', 'LobSystemInstance', 'EntityNamespace', 'Entity'
        )
        if ($ExternalLists.Count -gt 0) {
            $ExternalLists | Select-Object -Property $externalListColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $externalListsCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $externalListsCsvPath -Value ('"' + ($externalListColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($ExternalLists) -Depth 6 |
            Set-Content -Path $externalListsJsonPath -Encoding UTF8
    }

    $sharePointAlertsCsvPath = $null
    $sharePointAlertsJsonPath = $null
    if ($PSBoundParameters.ContainsKey('SharePointAlerts')) {
        $sharePointAlertsCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-sharepointalerts-{1}.csv' -f $BaseName, $timestamp)
        $sharePointAlertsJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-sharepointalerts-{1}.json' -f $BaseName, $timestamp)
        $sharePointAlertColumns = @(
            'SiteUrl', 'WebUrl', 'AlertId', 'Title', 'AlertTemplateName', 'AlertType', 'ListUrl', 'ListId',
            'ItemId', 'EventType', 'AlertFrequency', 'AlertTime', 'Status', 'DeliveryChannels', 'AlwaysNotify',
            'DynamicRecipient', 'Filter', 'UserId', 'UserLoginName'
        )
        if ($SharePointAlerts.Count -gt 0) {
            $SharePointAlerts | Select-Object -Property $sharePointAlertColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $sharePointAlertsCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $sharePointAlertsCsvPath -Value ('"' + ($sharePointAlertColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($SharePointAlerts) -Depth 6 |
            Set-Content -Path $sharePointAlertsJsonPath -Encoding UTF8
    }

    $bcsCsvPath = $null
    $bcsJsonPath = $null
    if ($PSBoundParameters.ContainsKey('BcsApplications')) {
        $htmlParams['BcsApplications'] = @($BcsApplications)
        $htmlParams['BcsInventoryComplete'] = $BcsInventoryComplete
        $bcsCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-bcs-{1}.csv' -f $BaseName, $timestamp)
        $bcsJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-bcs-{1}.json' -f $BaseName, $timestamp)
        $bcsColumns = @(
            'WebApplicationUrls', 'BdcServiceApplicationId', 'LobSystemName', 'LobSystemType',
            'LobSystemInstances', 'EntityCount', 'LobEntities'
        )
        if ($BcsApplications.Count -gt 0) {
            $BcsApplications | Select-Object -Property $bcsColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $bcsCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $bcsCsvPath -Value ('"' + ($bcsColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($BcsApplications) -Depth 6 |
            Set-Content -Path $bcsJsonPath -Encoding UTF8
    }

    $secureStoreCsvPath = $null
    $secureStoreJsonPath = $null
    if ($PSBoundParameters.ContainsKey('SecureStoreApplications')) {
        $htmlParams['SecureStoreApplications'] = @($SecureStoreApplications)
        $htmlParams['SecureStoreInventoryComplete'] = $SecureStoreInventoryComplete
        $secureStoreCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-securestore-{1}.csv' -f $BaseName, $timestamp)
        $secureStoreJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-securestore-{1}.json' -f $BaseName, $timestamp)
        $secureStoreColumns = @(
            'WebApplicationUrls', 'SecureStoreProxyName', 'SecureStoreProxyId', 'Name', 'FriendlyName', 'ContactEmail',
            'ApplicationType', 'CredentialManagementUrl', 'TicketTimeoutMinutes'
        )
        if ($SecureStoreApplications.Count -gt 0) {
            $SecureStoreApplications | Select-Object -Property $secureStoreColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $secureStoreCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $secureStoreCsvPath -Value ('"' + ($secureStoreColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($SecureStoreApplications) -Depth 6 |
            Set-Content -Path $secureStoreJsonPath -Encoding UTF8
    }

    $profileMappingsCsvPath = $null
    $profileMappingsJsonPath = $null
    if ($PSBoundParameters.ContainsKey('ProfilePropertyMappings')) {
        $htmlParams['ProfilePropertyMappings'] = @($ProfilePropertyMappings)
        $htmlParams['ProfileInventoryComplete'] = $ProfileInventoryComplete
        $profileMappingsCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-profilemappings-{1}.csv' -f $BaseName, $timestamp)
        $profileMappingsJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-profilemappings-{1}.json' -f $BaseName, $timestamp)
        $profileMappingColumns = @(
            'WebApplicationUrls', 'UserProfileProxyName', 'UserProfileProxyId', 'ConnectionName', 'ConnectionType',
            'PropertyName', 'PropertyDisplayName', 'PropertyMapping', 'Direction', 'PropertyLength', 'PropertyUsage',
            'SynchronizedInSharePointOnline', 'BuiltInProperty'
        )
        if ($ProfilePropertyMappings.Count -gt 0) {
            $ProfilePropertyMappings | Select-Object -Property $profileMappingColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $profileMappingsCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $profileMappingsCsvPath -Value ('"' + ($profileMappingColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($ProfilePropertyMappings) -Depth 6 |
            Set-Content -Path $profileMappingsJsonPath -Encoding UTF8
    }

    $eventReceiverCsvPath = $null
    $eventReceiverJsonPath = $null
    if ($PSBoundParameters.ContainsKey('EventReceiverClasses')) {
        $htmlParams['EventReceiverClasses'] = @($EventReceiverClasses)
        $eventReceiverCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-eventreceivers-{1}.csv' -f $BaseName, $timestamp)
        $eventReceiverJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-eventreceivers-{1}.json' -f $BaseName, $timestamp)
        $eventReceiverColumns = @(
            'SiteUrl', 'Assembly', 'AssemblyName', 'AssemblyVersion', 'PublicKeyToken', 'Class', 'ReceiverCount',
            'ListCount', 'EventTypes', 'FirstListUrl', 'SolutionMatch', 'FarmSolutionName', 'PackageName', 'Ignored'
        )
        if ($EventReceiverClasses.Count -gt 0) {
            $EventReceiverClasses | Select-Object -Property $eventReceiverColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $eventReceiverCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $eventReceiverCsvPath -Value ('"' + ($eventReceiverColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($EventReceiverClasses) -Depth 6 |
            Set-Content -Path $eventReceiverJsonPath -Encoding UTF8
    }

    $workflowAssociationCsvPath = $null
    $workflowAssociationJsonPath = $null
    if ($PSBoundParameters.ContainsKey('WorkflowAssociations')) {
        $htmlParams['WorkflowAssociations'] = @($WorkflowAssociations)
        $workflowAssociationCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-workflow-associations-{1}.csv' -f $BaseName, $timestamp)
        $workflowAssociationJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-workflow-associations-{1}.json' -f $BaseName, $timestamp)
        $workflowAssociationColumns = @('SiteUrl', 'WebUrl', 'Scope', 'ListTitle', 'ListUrl', 'WorkflowName', 'Counted', 'RunningInstances')
        if ($WorkflowAssociations.Count -gt 0) {
            $WorkflowAssociations | Select-Object -Property $workflowAssociationColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $workflowAssociationCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $workflowAssociationCsvPath -Value ('"' + ($workflowAssociationColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($WorkflowAssociations) -Depth 6 |
            Set-Content -Path $workflowAssociationJsonPath -Encoding UTF8
    }

    $customFarmFeatureCsvPath = $null
    $customFarmFeatureJsonPath = $null
    if ($PSBoundParameters.ContainsKey('CustomFarmFeatures')) {
        $htmlParams['CustomFarmFeatures'] = @($CustomFarmFeatures)
        $customFarmFeatureCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-custom-farm-features-{1}.csv' -f $BaseName, $timestamp)
        $customFarmFeatureJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-custom-farm-features-{1}.json' -f $BaseName, $timestamp)
        $customFarmFeatureColumns = @(
            'SiteUrl', 'FeatureId', 'FeatureName', 'FeatureTitle', 'Scope', 'SolutionName', 'IsFullTrust', 'ActivationCount', 'FirstWebUrl'
        )
        if ($CustomFarmFeatures.Count -gt 0) {
            $CustomFarmFeatures | Select-Object -Property $customFarmFeatureColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $customFarmFeatureCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $customFarmFeatureCsvPath -Value ('"' + ($customFarmFeatureColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($CustomFarmFeatures) -Depth 6 |
            Set-Content -Path $customFarmFeatureJsonPath -Encoding UTF8
    }

    $webCsvPath = $null
    $webJsonPath = $null
    if ($PSBoundParameters.ContainsKey('Webs')) {
        $webCsvPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-webs-{1}.csv' -f $BaseName, $timestamp)
        $webJsonPath = Join-Path -Path $OutputFolder -ChildPath ('{0}-webs-{1}.json' -f $BaseName, $timestamp)
        $webColumns = @(
            'SiteUrl', 'WebUrl', 'Title', 'RelativeUrl', 'Depth', 'ParentWebUrl', 'IsAppWeb', 'Template',
            'TemplateLanguageLcid', 'TemplateLanguageTag', 'HasUniquePermissions', 'LastModified', 'ListCount',
            'LibraryCount', 'CustomFarmFeatureCount', 'CustomFarmFeatureSolutions', 'CustomFarmFeatureNames',
            'ScanSeconds', 'WebInventoryComplete', 'WebInventoryWarnings'
        )
        if ($Webs.Count -gt 0) {
            $Webs | Select-Object -Property $webColumns |
                ConvertTo-SPSCsvSafeRecord |
                Export-Csv -Path $webCsvPath -NoTypeInformation -Encoding UTF8
        }
        else {
            Set-Content -Path $webCsvPath -Value ('"' + ($webColumns -join '","') + '"') -Encoding UTF8
        }
        ConvertTo-Json -InputObject @($Webs) -Depth 6 |
            Set-Content -Path $webJsonPath -Encoding UTF8
    }

    $solutionPackageCsvPath = $null
    $solutionAssemblyCsvPath = $null
    $solutionPackageJsonPath = $null
    $solutionPackageRecords = @($SolutionPackages | Where-Object { $null -ne $_ })
    if ($solutionPackageRecords.Count -gt 0) {
        $htmlParams['SolutionPackages'] = $solutionPackageRecords
        $packageOutput = Export-SPSSolutionPackageReport -InputObject $solutionPackageRecords -OutputFolder $OutputFolder -BaseName $BaseName -Timestamp $timestamp
        $solutionPackageCsvPath = $packageOutput.PackageCsvPath
        $solutionAssemblyCsvPath = $packageOutput.AssemblyCsvPath
        $solutionPackageJsonPath = $packageOutput.JsonPath
    }

    # One file for a small farm. A large one gets an entry page, named as the single file would be, and the table
    # of its site collections on pages of their own in the same folder.
    $htmlPages = @(ConvertTo-SPSInventoryHtml @htmlParams -FileName ([System.IO.Path]::GetFileName($htmlPath)) -SplitThreshold $HtmlSplitThreshold -RowsPerPage $HtmlRowsPerPage)
    $htmlPagePaths = [System.Collections.Generic.List[System.String]]::new()
    foreach ($htmlPage in $htmlPages) {
        $pagePath = Join-Path -Path $OutputFolder -ChildPath $htmlPage.Name
        $htmlPage.Html | Set-Content -Path $pagePath -Encoding UTF8
        if ($htmlPage.Kind -ne 'Entry') {
            $htmlPagePaths.Add($pagePath)
        }
    }

    $totalSizeGb = 0.0
    foreach ($record in $siteRecords) {
        if ($null -ne $record.SizeGB) {
            try {
                $totalSizeGb += [double]$record.SizeGB
            }
            catch {
                continue
            }
        }
    }

    # The site collections whose SharePoint 2013 workflow signals are not collected because Workflow Manager could not be read.
    $workflowManagerSignal = @(Get-SPSWorkflowManagerSignalName)

    $manifest = [PSCustomObject]@{
        ReportPackVersion = '1.0'
        GeneratedOn = (Get-Date).ToString('o')
        BaseName = $BaseName
        Timestamp = $timestamp
        Summary = [PSCustomObject]@{
            TotalRecords = @($records).Count
            SiteCollections = @($siteRecords).Count
            WebApplicationFailures = @($records | Where-Object { $_.InventoryScope -eq 'WebApplication' }).Count
            PartialAssessments = @($siteRecords | Where-Object { $_.AssessmentStatus -eq 'Partial' }).Count
            FailedAssessments = @($siteRecords | Where-Object { $_.AssessmentStatus -eq 'Failed' }).Count
            TotalContentGB = [math]::Round($totalSizeGb, 4)
            AlertCount = @($alerts).Count
            ExcludedPersonalSites = $ExcludedPersonalSiteCount
            ExcludedSiteMasters = $ExcludedSiteMasterCount
            TargetMode = $targetProfile.TargetMode
            BcsInventoryComplete = if ($PSBoundParameters.ContainsKey('BcsApplications')) { $BcsInventoryComplete } else { $null }
            SecureStoreInventoryComplete = if ($PSBoundParameters.ContainsKey('SecureStoreApplications')) { $SecureStoreInventoryComplete } else { $null }
            ProfileInventoryComplete = if ($PSBoundParameters.ContainsKey('ProfilePropertyMappings')) { $ProfileInventoryComplete } else { $null }
            SolutionPackageCount = if ($solutionPackageRecords.Count -gt 0) { $solutionPackageRecords.Count } else { $null }
            SolutionPackageIssueCount = if ($solutionPackageRecords.Count -gt 0) { @($solutionPackageRecords | Where-Object { [string]$_.Status -ne 'Inspected' }).Count } else { $null }
            WebCount = if ($PSBoundParameters.ContainsKey('Webs')) { @($Webs).Count } else { $null }
            LightScanSiteCount = @($siteRecords | Where-Object { [string]$_.ScanProfile -eq 'Light' }).Count
            WorkflowManagerUnreadSiteCount = @($siteRecords | Where-Object { @(Get-SPSNotCollectedSignalName -Value $_.NotCollectedSignals | Where-Object { $workflowManagerSignal -contains $_ }).Count -gt 0 }).Count
        }
        Timing = $Timing
        Files = [PSCustomObject]@{
            InventoryCsv = $csvPath
            InventoryJson = $jsonPath
            InventoryHtml = $htmlPath
            InventoryHtmlPages = $htmlPagePaths.ToArray()
            SitesJson = $sitesJsonPath
            AuthJson = $authJsonPath
            WorkflowsJson = $workflowsJsonPath
            AppsJson = $appsJsonPath
            PublishingJson = $publishingJsonPath
            PermissionsJson = $permissionsJsonPath
            IrmLocksJson = $irmLocksJsonPath
            LargeContentJson = $largeContentJsonPath
            CollaborationJson = $collaborationJsonPath
            AlertsJson = $alertsJsonPath
            AlertsCsv = $alertsCsvPath
            ContentTypesCsv = $contentTypesCsvPath
            ContentTypesJson = $contentTypesJsonPath
            ManagedMetadataCsv = $managedMetadataCsvPath
            ManagedMetadataJson = $managedMetadataJsonPath
            ExternalListsCsv = $externalListsCsvPath
            ExternalListsJson = $externalListsJsonPath
            SharePointAlertsCsv = $sharePointAlertsCsvPath
            SharePointAlertsJson = $sharePointAlertsJsonPath
            BcsCsv = $bcsCsvPath
            BcsJson = $bcsJsonPath
            SecureStoreCsv = $secureStoreCsvPath
            SecureStoreJson = $secureStoreJsonPath
            ProfileMappingsCsv = $profileMappingsCsvPath
            ProfileMappingsJson = $profileMappingsJsonPath
            EventReceiversCsv = $eventReceiverCsvPath
            EventReceiversJson = $eventReceiverJsonPath
            WorkflowAssociationsCsv = $workflowAssociationCsvPath
            WorkflowAssociationsJson = $workflowAssociationJsonPath
            CustomFarmFeaturesCsv = $customFarmFeatureCsvPath
            CustomFarmFeaturesJson = $customFarmFeatureJsonPath
            WebsCsv = $webCsvPath
            WebsJson = $webJsonPath
            SolutionsJson = if ($SolutionJsonPath) { $SolutionJsonPath } else { $null }
            SolutionPackagesCsv = $solutionPackageCsvPath
            SolutionAssembliesCsv = $solutionAssemblyCsvPath
            SolutionPackagesJson = $solutionPackageJsonPath
        }
    }
    ConvertTo-Json -InputObject $manifest -Depth 6 | Set-Content -Path $manifestJsonPath -Encoding UTF8

    return [PSCustomObject]@{
        CsvPath  = $csvPath
        JsonPath = $jsonPath
        HtmlPath = $htmlPath
        HtmlPagePaths = $htmlPagePaths.ToArray()
        SitesJsonPath = $sitesJsonPath
        AuthJsonPath = $authJsonPath
        WorkflowsJsonPath = $workflowsJsonPath
        AppsJsonPath = $appsJsonPath
        PublishingJsonPath = $publishingJsonPath
        PermissionsJsonPath = $permissionsJsonPath
        IrmLocksJsonPath = $irmLocksJsonPath
        LargeContentJsonPath = $largeContentJsonPath
        CollaborationJsonPath = $collaborationJsonPath
        AlertsJsonPath = $alertsJsonPath
        AlertsCsvPath = $alertsCsvPath
        ManifestJsonPath = $manifestJsonPath
        ContentTypesCsvPath = $contentTypesCsvPath
        ContentTypesJsonPath = $contentTypesJsonPath
        ManagedMetadataCsvPath = $managedMetadataCsvPath
        ManagedMetadataJsonPath = $managedMetadataJsonPath
        ExternalListsCsvPath = $externalListsCsvPath
        ExternalListsJsonPath = $externalListsJsonPath
        SharePointAlertsCsvPath = $sharePointAlertsCsvPath
        SharePointAlertsJsonPath = $sharePointAlertsJsonPath
        BcsCsvPath = $bcsCsvPath
        BcsJsonPath = $bcsJsonPath
        SecureStoreCsvPath = $secureStoreCsvPath
        SecureStoreJsonPath = $secureStoreJsonPath
        ProfileMappingsCsvPath = $profileMappingsCsvPath
        ProfileMappingsJsonPath = $profileMappingsJsonPath
        EventReceiversCsvPath = $eventReceiverCsvPath
        EventReceiversJsonPath = $eventReceiverJsonPath
        WorkflowAssociationsCsvPath = $workflowAssociationCsvPath
        WorkflowAssociationsJsonPath = $workflowAssociationJsonPath
        CustomFarmFeaturesCsvPath = $customFarmFeatureCsvPath
        CustomFarmFeaturesJsonPath = $customFarmFeatureJsonPath
        WebsCsvPath = $webCsvPath
        WebsJsonPath = $webJsonPath
        SolutionPackagesCsvPath = $solutionPackageCsvPath
        SolutionAssembliesCsvPath = $solutionAssemblyCsvPath
        SolutionPackagesJsonPath = $solutionPackageJsonPath
    }
}

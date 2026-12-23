function Get-SPSSiteCustomization {
    <#
        .SYNOPSIS
        Collects the customization signals of a single site collection.

        .DESCRIPTION
        Inspects one site collection and returns the signals that drive the migration
        complexity score: 2010 vs 2013 workflows, app inventory and app-web signals,
        publishing and customized-page signals, InfoPath forms, IRM-enabled lists,
        large-content migration risks (large lists/views, checked-out files, file
        versions), site lock state, sandbox solutions, custom master page, unique
        permissions, custom event receivers, and whether the site activates a feature
        that comes from a custom farm solution (correlated through the farm-solution
        map).

        EventReceivers counts only custom event receivers (those registered from a
        non-Microsoft assembly). Out-of-the-box receivers on native lists are ignored so
        they do not inflate the score. Only the receivers of lists and libraries are read, not
        those of webs, site collections or content types. SharePoint registers one receiver
        per event type and per list, so a class that listens to six events on a hundred lists
        counts 600. EventReceiverExamples names up to five of the assemblies and classes behind
        the count, with how many receivers and lists each has and where the first one is, and the
        farm solution that ships the assembly when SolutionAssemblyIndex is given. EventReceiverClasses
        holds one row for each assembly and class (up to 200 per site collection, the first that the
        scan meets, and a count that stays exact when rows are left out), for the event receiver
        report. When a receiver cannot be grouped or the rows cannot be built, the site keeps its counts
        and the rest of its signals, has no rows and a warning gives the reason.

        A custom receiver whose assembly the operator ignores (IgnoredEventReceiverAssembly, from
        EventReceivers.IgnoreAssemblies of the settings: an antivirus or a backup agent, for example) is not
        counted in EventReceivers, so it is not in the score either. IgnoredEventReceivers counts such
        receivers, and the rows of EventReceiverClasses that they make are marked Ignored, so that the event
        receiver report still lists them. EventReceiverExamples leaves them out, as it describes the count.
        EventReceiverAssemblyTotals holds one row for each assembly (SiteUrl, AssemblyName, PublicKeyToken,
        ReceiverCount, Ignored) with all its custom receivers, the ignored ones included: the farm-wide
        weight of an assembly is read from them and not from the rows of EventReceiverClasses, which stop
        at 200 groups and are missing when they cannot be built.

        UsesCustomFarmFeature and UsesFullTrustCode say that a site collection activates a feature of a custom
        farm solution, and not which one. CustomFarmFeatures holds one row for each such feature that the site
        collection or its webs activate (SiteUrl, FeatureId, FeatureName, FeatureTitle, Scope, SolutionName,
        IsFullTrust, ActivationCount, FirstWebUrl), and each web-scope feature is one row with the number of webs
        that activate it and the first of them, whatever the number of webs. CustomFarmFeatureCount counts the
        features, CustomFarmFeatureSolutions names the farm solutions behind them, and CustomFarmFeatureExamples
        gives the first five, the ones that most webs activate first. They are named with CustomFeatureCatalog
        (the farm map, and the inspected packages for what the farm does not give). The features of every web
        are read, also once both signals are raised, because they are listed: the collections of features of
        the webs are already read for the publishing and the modern experience signals.

        Workflows are split by platform because their migration cost differs sharply:

        - Workflow2010Count counts classic SPWorkflowAssociation objects (the SharePoint
          2010 workflow platform, whose engine is retired in SharePoint Online, so those
          workflows always need a rebuild).
        - Workflow2010RunningInstanceCount counts active 2010 workflow instances where
          runtime counters are exposed by the platform, with those of the previous versions
          of a workflow, which SharePoint keeps as associations of their own and which are
          not in Workflow2010Count.
        - Workflow2010Examples names up to five of the associations behind these counts (the
          workflow, its list or library and web, and its running instances), and
          WorkflowAssociations holds one row for each association, for the workflow
          association report. The rows of the counted associations add up to
          Workflow2010Count and all the rows add up to Workflow2010RunningInstanceCount (each
          association is read once, so that its row and the total have the same number); the
          rows of the previous versions stop at 1000 for a site collection, and the counts
          stay exact. When the rows cannot be built, the site keeps its counts, and a warning gives
          the reason.
        - Workflow2013Count counts Workflow Manager subscriptions (the SharePoint 2013
          platform), read through WorkflowServicesManager. When Workflow Manager is not
          connected to the web application, or cannot be read, nobody can count them: the signal
          is not collected, which is not the same as 0 (it is $null, and NotCollectedSignals names
          it), so that a 0 always means that none was found. A farm that has no Workflow Manager
          (IsConnected is false) does not make the collection partial for that. A Workflow Manager
          that cannot be checked (the manager cannot be created, or IsConnected cannot be read) or
          read (it cannot be reached, access is denied, or the site collection refuses the call, as
          one that is locked read-only does) does: a warning gives the reason, because nobody knows
          then whether it is connected. Once a web cannot be read the other webs of the site
          collection are not asked, because the answer would be the same. WorkflowManagerNotConnected
          is true when it is not connected (IsConnected is false): it is not a column, and the
          assessment reads it to say so in the log.
        - Workflow2013RunningInstanceCount counts active Workflow Manager instances where
          the instance API is available, and is not collected where it is not.

        InfoPathFormCount counts the InfoPath-driven lists and libraries on the site
        (InfoPath form libraries, and lists whose forms were customized with InfoPath).
        InfoPath Forms Services is retired and has no equivalent in SharePoint Online, so
        those forms must be rebuilt (Power Apps) - often a migration blocker.

        IrmEnabledListCount counts lists and libraries where IRM is enabled. SiteLockState
        is the lock state of the site collection (Unlock, NoAdditions, ReadOnly, NoAccess or
        Unknown) and IsLockedSite is true for any state other than Unlock and Unknown. Only a
        NoAccess lock makes the site unreadable, so that the migration tools skip it:
        HasNoAccessLock flags it, and the example configuration treats it as blocking.
        NoAdditions and ReadOnly restrict changes, not reading, and are often a deliberate
        migration freeze. A NoAccess lock also makes SharePoint refuse to read the lock flags
        themselves ("Access to this Web site has been blocked"): that error is how the lock is
        recognized (IsReadLocked, which still reads, says the same), and the rest of the site
        collection cannot be read either, so its assessment stays Partial. A flag that cannot be
        read for another reason leaves the state Unknown, marks the site collection partial and
        writes a warning.

        PublishingInfrastructureEnabled, PublishingWebCount, PublishingPageCount and
        PublishingPageLayoutCount describe classic publishing dependencies: the
        Publishing Infrastructure site feature, the webs that activate the Publishing
        feature, the items in their Pages libraries and the distinct page layouts those
        pages use. Publishing sites usually need extensive remediation, so these are
        weighted rather than blocking by default.

        CustomizedPageCount counts customized (unghosted) pages at the root of each web,
        for example a default.aspx edited with SharePoint Designer. Migration reverts
        them to their default state. Files last modified by the System Account are
        ignored, and list view and form pages are not scanned.

        CustomPermissionLevelCount counts the distinct custom permission levels defined in
        the site collection (the root web and any web with unique permission levels).
        Levels SharePoint provisions are recognized by type and by name, see the
        PermissionLevels parameter. EmailEnabledListCount counts lists with incoming
        e-mail enabled (an e-mail alias is set), a feature SharePoint Online does not
        offer. HtmlFileCount counts .htm and .html files in document libraries, but only
        when ScanHtmlFile is set because they matter only where the web application uses
        Permissive browser file handling; SharePoint Online enforces Strict, so those
        files prompt a download instead of opening in the browser. System catalogs
        (/_catalogs/) are skipped.

        ManagedMetadataListCount counts the lists and libraries with at least one visible
        managed metadata column (Enterprise Keywords included), ManagedMetadataColumnCount
        counts those columns and ManagedMetadataTermSetCount the distinct term sets they
        use. Those lists depend on the term store, so they are best migrated together with
        it. ManagedMetadataLists holds one row per list, like the SMAT Managed Metadata
        Columns report; term set IDs are read from the field definitions, so the term
        store service is not called and term set names are not resolved.

        ExternalListCount counts the external lists on the site: lists backed by a
        Business Connectivity Services (BCS) external content type, whose items stay in
        the external system. BCS is retired in SharePoint Online, so those lists and the
        BCS applications behind them cannot be migrated there.
        ExternalLists holds one row per list with the BCS binding SharePoint stores with
        it (LOB system instance, entity namespace and entity name), like the SMAT
        External List report. The binding is read from the list definition, so neither
        the Business Data Connectivity service nor the external system is called. A list
        whose binding cannot be read is still counted, so it cannot hide a blocking
        signal; its row is left out and the collection is marked partial.

        SharePointAlertCount counts the alerts on the site: the "Alert Me" subscriptions
        of every user, in every web. Migration tools do not migrate them and SharePoint
        Online retired them from July 2026, so each notification has to be replaced (a
        SharePoint rule or a Power Automate flow); the count is informational and is not
        scored by default.
        SharePointAlerts holds one row per alert, like the SMAT Alerts report: where it
        applies (web, list or item), what triggers it, how often it is sent, its status
        and its owner. The rows are capped per site (MaxAlertRowsPerSite) while the count
        stays exact; an alert that cannot be read, or rows left out by the cap, mark the
        collection partial. The login name of the owner of each alert is personal data:
        SharePointAlertSettings can turn it off, and the owners are then not looked up.

        SubsiteCount counts the webs below the root web of the site collection, MaxSubsiteDepth
        is the deepest level (1 for a web directly below the root web, 2 for one more level,
        and so on) and SubsiteExamples lists up to five of the deepest subsites. Subsites are
        supported in SharePoint Online, but modern SharePoint favors one site collection per
        unit of work connected by hub sites, so a large or deep hierarchy is a restructuring
        topic to plan, not a blocker: the signals are weighted, never blocking by default.
        The app webs created by add-ins are not subsites and are left out (see AppWebCount).
        A web whose URL cannot be placed below the site collection marks the collection
        partial.

        CheckedOutFileCount counts the checked-out files of the document libraries (the files that the list
        gives as checked out, and those that a query finds), and CheckedOutFileExamples lists up to five of
        the libraries with their number. At most MaxItemsForCheckedOutFileScanPerLibrary files are read in
        each library, so that the time spent on a library that has a lot of them is bounded: a library that
        has more leaves the count a lower bound (see LowerBoundSignals), its example says "at least", and a
        warning says where the scan stopped.

        LargeExcelFileCount counts the Excel workbooks (.xlsx) in document libraries that are at
        least LargeExcelFileSizeMB large (10 MB by default): SharePoint Online does not open a
        workbook above that size in the browser, it asks the user to open it in Excel. The workbooks
        are migrated; the signal tells which users to warn. LargeExcelFileExamples lists up to five
        of them with their size. System catalogs (/_catalogs/) are skipped, and at most
        MaxItemsForExcelFileScanPerLibrary workbooks are checked in each library.

        AudienceTargetedItemCount counts the list items that target an audience (the Target
        Audiences column, which a list has once the audience targeting was enabled on it, and a Pages
        library has from the start), AudienceTargetedListCount the lists that hold them, and
        AudienceTargetedExamples lists up to five of those lists with the number of items and the
        audiences that they target. The audience data does not migrate to SharePoint Online: the
        items are shown to every reader afterwards, until the targeting is rebuilt. An audience is
        shown by its name when the User Profile service can give it, and by its ID when it cannot (the
        audience may have been deleted); a distribution list by its common name and a SharePoint group
        by its name. Hidden lists and the system catalogs are left out, and at most
        MaxItemsForAudienceTargetingScanPerList items are read in each list: a list above it leaves the
        counts as lower bounds (see LowerBoundSignals) and does not make the collection partial.

        SiteNotebookCount counts the site notebooks: the OneNote notebooks of the Site Assets library
        (a folder that SharePoint marks as a notebook) whose name ends in Notebook, as the SMAT scan
        reads them. The notebook that the Site Notebook feature creates is named after the site, and
        the name changes with the migration, so the links to it break. SiteNotebookExamples lists up to
        five of them. At most MaxItemsForNotebookScanPerLibrary folders of the library are read.

        CustomizedProfilePageCount is 1 when the site collection is a My Site host (the template
        SPSMSITEHOST) and its profile page, Person.aspx at the root of its root web, is customized
        (unghosted), which is where the SMAT Customized Profile Pages scan starts from.
        CustomizedProfilePageExamples gives the page. SharePoint Online has a profile experience of its
        own, which cannot be customized, so the customization does not migrate. The page is a customized
        page too: it is counted in CustomizedPageCount as well, with the same rule (a file last modified
        by the System Account is ignored). A change that does not customize the page, such as web parts
        that a browser adds or moves, and the web parts that a user changed for himself, is not seen: SMAT
        compares the page with a default that is not published.

        The modern-readiness signals say what keeps a site collection in the classic experience.
        AlternateCssUrlCount counts the webs that set an alternate CSS URL. XsltListViewCount counts
        the list views that render with a customized XSLT (an XslLink that is not a style sheet that
        SharePoint ships, such as a file of the Style Library, or an Xsl of their own), leaving out
        personal views, hidden views and the views of hidden lists.
        ScriptWebPartCount counts the Script Editor web parts and the Content Editor web parts that
        embed a script or link to a file, read on the home page of each web and on the pages of
        its Site Pages and Pages libraries, up to MaxItemsForWebPartScanPerLibrary pages in each
        library. ClassicExperienceOptOutCount counts the site collection and the webs that opted out
        of the modern list and library experience (the site collection feature and the web feature
        that do it), and ClassicExperienceListCount the lists, hidden ones left out, whose "List
        experience" setting is classic; a SharePoint without the modern list experience has no such
        setting, and the count stays 0 without marking the collection partial. Each has an Examples
        value with up to five of them. ModernBlockerCount and ModernBlockers bring those signals, the
        custom master page and the publishing features together: the number of kinds of blocker and
        one text for the reports. A setting that cannot be read marks the collection partial and
        writes a warning, it is never taken for a site without the signal.

        The returned hashtable is designed to be passed straight to
        Measure-SPSSiteComplexity. CustomizationInventoryComplete is false when a signal
        cannot be read; partial results are returned with warnings rather than aborting
        collection of the remaining site data.

        A scan that stops at its cap (the MaxItemsFor settings of LargeContentThresholds) did not
        fail: it read what it was allowed to read. Its count is a lower bound, a warning says where
        the scan stopped, and the collection stays complete. LowerBoundSignals names the signals
        whose count is a lower bound (CheckedOutFileCount, FileVersionCount, PublishingPageLayoutCount,
        ScriptWebPartCount, HtmlFileCount, LargeExcelFileCount, AudienceTargetedListCount,
        AudienceTargetedItemCount and SiteNotebookCount), in that order and separated by a
        semicolon, or is empty. A scan that cannot read still marks the collection partial, and
        one that reached its cap in a library and failed in another is both.

        A collector that the operator skipped (Collectors.Exclude of the settings, see ExcludedCollector) does
        not run: its signal is not collected, which is not the same as 0. The signal and its examples are $null
        and NotCollectedSignals names the signals, as the names of their columns separated by a semicolon, or is
        empty. A skipped collector does not make the collection partial. The signals of the SharePoint 2013
        workflows (Workflow2013Count, Workflow2013RunningInstanceCount) are not collected in the same way when
        Workflow Manager cannot be read.

        ContentTypes contains web definitions and list bindings, including standard
        types. ContentTypeCount counts distinct web-definition IDs in the collection;
        ListContentTypeBindingCount counts list bindings, not distinct designs or items.
        ContentTypeInventoryComplete is false and a warning is emitted when collection
        is partial. Content-type presence alone is not a migration blocker.

        Requires the SharePoint commands (see Import-SPSSharePointCommand) and to run as
        the farm account on a farm server.

        .PARAMETER Site
        The SPSite object to inspect (from Get-SPSite or a web application's Sites
        collection).

        .PARAMETER CustomFeatureId
        Optional list of feature IDs known to come from custom farm solutions (typically
        built from Get-SPSFarmSolutionMap). A site activating one of these is flagged with
        the UsesCustomFarmFeature signal, which the scoring config can treat as blocking.
        The features that it activates are listed too (see CustomFarmFeatures).

        .PARAMETER FullTrustFeatureId
        Optional list of feature IDs known to come from custom *full-trust* solutions
        (solutions that deploy a global assembly, i.e. IsFullTrustCode in the farm-solution
        map). A site activating one of these is flagged with the UsesFullTrustCode signal,
        a strong "not portable to SharePoint Online" indicator that the scoring config can
        treat as blocking.

        .PARAMETER LargeContentThresholds
        Optional thresholds for large-content parity signals:
        LargeListItemCount, LargeListViewRowLimit, CheckedOutFileCount,
        FileVersionCount, and MaxItemsForVersionScanPerLibrary. Also reads
        MaxItemsForCheckedOutFileScanPerLibrary, which caps how many checked-out files are read
        per document library (2000 by default), MaxItemsForPublishingPageScanPerLibrary, which
        caps how many pages per Pages library are read to count page layouts, and
        MaxItemsForHtmlFileScanPerLibrary,
        which caps how many .htm and .html files are counted per library,
        LargeExcelFileSizeMB (10 by default), the size from which a workbook is large,
        MaxItemsForExcelFileScanPerLibrary, which caps how many workbooks are checked per library, and
        MaxItemsForWebPartScanPerLibrary, which caps how many pages of each Site Pages or Pages
        library have their web parts read, MaxItemsForAudienceTargetingScanPerList, which caps
        how many items of a list with audience targeting are read, and MaxItemsForNotebookScanPerLibrary,
        which caps how many folders of the Site Assets library are read to find the site notebooks.
        MaxAlertRowsPerSite caps how many alert rows are exported per site collection.

        .PARAMETER PermissionLevels
        Optional permission-level settings. BuiltInNames lists permission level names to
        treat as provisioned by SharePoint, in addition to the English names built in
        (View Only, Approve, Manage Hierarchy, Restricted Read, Restricted Interfaces for
        Translation, Moderate, Records Center Web Service Submitters). Add the localized names on a
        non-English farm, otherwise those levels are reported as custom.

        .PARAMETER SharePointAlertSettings
        Optional SharePointAlerts settings. IncludeUserLogin (default $true) says whether the
        login name of the owner of each alert is collected; a value that is not a boolean is
        rejected.

        .PARAMETER SolutionAssemblyIndex
        Optional index of the assemblies of the inspected solution packages (from
        Get-SPSSolutionAssemblyIndex). When it is given, each row of EventReceiverClasses says
        which package, and which farm solution, ships the assembly of the receivers, or that none
        does. Leave it out when no package was inspected: the rows then say NotChecked.

        .PARAMETER ExcludedCollector
        Optional names of the signals whose collection is skipped, as Collectors.Exclude of the settings gives
        them: FileVersionCount, CheckedOutFileCount, HtmlFileCount, LargeExcelFileCount, SiteNotebookCount, and
        AudienceTargetedListCount or AudienceTargetedItemCount (one scan gives both counts). A name that
        cannot be skipped, such as Workflow2010Count or InfoPathFormCount, is rejected. See Get-SPSCollectorOption.

        .PARAMETER IgnoredEventReceiverAssembly
        Optional patterns for the assemblies whose event receivers are ignored, as EventReceivers.IgnoreAssemblies
        of the settings gives them: the name of the assembly, or its full name, with the wildcards * and ?, matched
        without regard to case. A receiver of such an assembly is not counted in EventReceivers and is counted in
        IgnoredEventReceivers. A pattern that is empty, made only of wildcards or not valid is rejected. See
        Get-SPSEventReceiverOption.

        .PARAMETER CustomFeatureCatalog
        Optional catalog of the features of the custom farm solutions, from Get-SPSCustomFeatureCatalog. It names
        the features that the site collection activates (the name, the title, the farm solution): without it, the
        rows of CustomFarmFeatures only give the id and the scope of each feature.

        .PARAMETER ScanHtmlFile
        Counts .htm and .html files in document libraries. Set it for sites of a web
        application whose browser file handling is Permissive.

        .EXAMPLE
        $map = Get-SPSFarmSolutionMap -CustomSolutionPrefix @('contoso')
        $customIds = $map | Where-Object IsCustom | ForEach-Object FeatureIds
        $fullTrustIds = $map | Where-Object IsFullTrustCode | ForEach-Object FeatureIds
        Get-SPSSite 'https://intranet/sites/team' | ForEach-Object {
            Get-SPSSiteCustomization -Site $_ -CustomFeatureId $customIds -FullTrustFeatureId $fullTrustIds
        }
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Hashtable])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Object]
        $Site,

        [Parameter()]
        [System.String[]]
        $CustomFeatureId = @(),

        [Parameter()]
        [System.String[]]
        $FullTrustFeatureId = @(),

        [Parameter()]
        [System.Collections.IDictionary]
        $LargeContentThresholds = @{},

        [Parameter()]
        [System.Collections.IDictionary]
        $PermissionLevels = @{},

        [Parameter()]
        [System.Collections.IDictionary]
        $SharePointAlertSettings = @{},

        [Parameter()]
        [System.Collections.IDictionary]
        $SolutionAssemblyIndex = $null,

        [Parameter()]
        [System.String[]]
        $ExcludedCollector = @(),

        [Parameter()]
        [System.String[]]
        $IgnoredEventReceiverAssembly = @(),

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary]
        $CustomFeatureCatalog = $null,

        [Parameter()]
        [System.Management.Automation.SwitchParameter]
        $ScanHtmlFile
    )

    # Fail before the site collection is read when a name cannot be skipped.
    $notCollectedName = @((Get-SPSCollectorOption -Settings @{ Exclude = $ExcludedCollector }).NotCollected)
    $skipFileVersion = $notCollectedName -contains 'FileVersionCount'
    $skipCheckedOutFile = $notCollectedName -contains 'CheckedOutFileCount'
    $skipHtmlFile = $notCollectedName -contains 'HtmlFileCount'
    $skipLargeExcelFile = $notCollectedName -contains 'LargeExcelFileCount'
    $skipAudienceTargeting = $notCollectedName -contains 'AudienceTargetedItemCount'
    $skipSiteNotebook = $notCollectedName -contains 'SiteNotebookCount'
    # Fail before the site collection is read when a pattern of the ignored assemblies is not valid.
    $ignoredAssemblyPattern = @((Get-SPSEventReceiverOption -Settings @{ IgnoreAssemblies = $IgnoredEventReceiverAssembly }).IgnoreAssemblies)

    $signals = @{
        Workflow2010Count        = 0
        Workflow2010RunningInstanceCount = 0
        Workflow2010Examples     = ''
        WorkflowAssociations     = @()
        Workflow2013Count        = 0
        Workflow2013RunningInstanceCount = 0
        AppInstanceCount         = 0
        AppWebCount              = 0
        AppInstanceExamples      = ''
        PublishingInfrastructureEnabled = $false
        PublishingWebCount       = 0
        PublishingPageCount      = 0
        PublishingPageLayoutCount = 0
        PublishingPageLayoutExamples = ''
        CustomizedPageCount      = 0
        CustomizedPageExamples   = ''
        CustomPermissionLevelCount = 0
        CustomPermissionLevelExamples = ''
        EmailEnabledListCount    = 0
        EmailEnabledListExamples = ''
        HtmlFileCount            = 0
        HtmlFileExamples         = ''
        ManagedMetadataListCount = 0
        ManagedMetadataColumnCount = 0
        ManagedMetadataTermSetCount = 0
        ManagedMetadataExamples  = ''
        ExternalListCount        = 0
        ExternalListExamples     = ''
        SharePointAlertCount     = 0
        InfoPathFormCount        = 0
        IrmEnabledListCount      = 0
        IsLargeSite              = $false
        LargeListCount           = 0
        LargeListExamples        = ''
        LargeListViewCount       = 0
        LargeListViewExamples    = ''
        CheckedOutFileCount      = 0
        CheckedOutFileExamples   = ''
        FileVersionCount         = 0
        FileVersionExamples      = ''
        LargeExcelFileCount      = 0
        LargeExcelFileExamples   = ''
        AudienceTargetedListCount = 0
        AudienceTargetedItemCount = 0
        AudienceTargetedExamples = ''
        SiteNotebookCount        = 0
        SiteNotebookExamples     = ''
        CustomizedProfilePageCount = 0
        CustomizedProfilePageExamples = ''
        IsLockedSite             = $false
        HasNoAccessLock          = $false
        SiteLockState            = 'Unknown'
        SandboxSolutions         = 0
        CustomMasterPage         = $false
        AlternateCssUrlCount     = 0
        AlternateCssUrlExamples  = ''
        XsltListViewCount        = 0
        XsltListViewExamples     = ''
        ScriptWebPartCount       = 0
        ScriptWebPartExamples    = ''
        ClassicExperienceOptOutCount = 0
        ClassicExperienceOptOutExamples = ''
        ClassicExperienceListCount = 0
        ClassicExperienceListExamples = ''
        ModernBlockerCount       = 0
        ModernBlockers           = ''
        UniquePermissionsCount   = 0
        EventReceivers           = 0
        IgnoredEventReceivers    = 0
        EventReceiverClasses     = @()
        EventReceiverAssemblyTotals = @()
        EventReceiverExamples    = ''
        SubsiteCount             = 0
        MaxSubsiteDepth          = 0
        SubsiteExamples          = ''
        UsesCustomFarmFeature    = $false
        UsesFullTrustCode        = $false
        CustomFarmFeatureCount   = 0
        CustomFarmFeatureSolutions = ''
        CustomFarmFeatureExamples = ''
        CustomFarmFeatures       = @()
        CustomizationInventoryComplete = $true
        LowerBoundSignals        = ''
        NotCollectedSignals      = ''
        ContentTypeCount         = 0
        ListContentTypeBindingCount = 0
        ContentTypeInventoryComplete = $true
    }
    $contentTypes = [System.Collections.Generic.List[object]]::new()
    $contentTypeIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $eventReceiverTable = [System.Collections.Generic.Dictionary[System.String, System.Object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    # The custom farm features that the site collection and its webs activate, one entry for each feature and scope.
    $customFeatureTable = [System.Collections.Generic.Dictionary[System.String, System.Object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    # The receivers by assembly, counted as EventReceivers and IgnoredEventReceivers are: they do not depend on the detail, which stops at 200 groups.
    $receiverAssemblyTotal = [System.Collections.Generic.Dictionary[System.String, System.Object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $maxEventReceiverGroup = 200
    $eventReceiverGroupsLeftOut = $false
    $eventReceiverDetailError = ''
    $workflowTable = [PSCustomObject]@{
        Current  = [System.Collections.Generic.List[object]]::new()
        Previous = [System.Collections.Generic.List[object]]::new()
    }
    $maxWorkflowPreviousVersion = 1000
    $workflowRowsLeftOut = $false
    $workflowRowError = ''
    $largeListExamples = [System.Collections.Generic.List[string]]::new()
    $largeListViewExamples = [System.Collections.Generic.List[string]]::new()
    $checkedOutFileExamples = [System.Collections.Generic.List[string]]::new()
    $fileVersionExamples = [System.Collections.Generic.List[string]]::new()
    $largeExcelFileExamples = [System.Collections.Generic.List[string]]::new()
    $audienceTargetedLists = [System.Collections.Generic.List[object]]::new()
    $siteNotebookExamples = [System.Collections.Generic.List[string]]::new()
    $customizedProfilePageExamples = [System.Collections.Generic.List[string]]::new()
    $appInstanceExamples = [System.Collections.Generic.List[string]]::new()
    $customizedPageExamples = [System.Collections.Generic.List[string]]::new()
    $customPermissionLevels = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $customPermissionLevelExamples = [System.Collections.Generic.List[string]]::new()
    $emailEnabledListExamples = [System.Collections.Generic.List[string]]::new()
    $subsites = [System.Collections.Generic.List[object]]::new()
    $htmlFileExamples = [System.Collections.Generic.List[string]]::new()
    $managedMetadataLists = [System.Collections.Generic.List[object]]::new()
    $managedMetadataExamples = [System.Collections.Generic.List[string]]::new()
    $managedMetadataTermSets = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $externalLists = [System.Collections.Generic.List[object]]::new()
    $externalListExamples = [System.Collections.Generic.List[string]]::new()
    $externalListCount = 0
    $sharePointAlerts = [System.Collections.Generic.List[object]]::new()
    $alertUserLogins = @{}
    $includeAlertUserLogin = (Get-SPSSharePointAlertOption -Settings $SharePointAlertSettings).IncludeUserLogin
    $alertRowsLeftOut = $false
    $unreadableAlertCount = 0
    $maxAlertWarnings = 5
    # The SharePoint 2013 platform: no web could be read (Workflow Manager is not connected, or a read failed), or
    # only the running instances could not. Either way a count would be a 0 that nobody measured.
    $workflowManagerUnread = $false
    $workflowRunningUnread = $false
    $workflowManagerNotConnected = $false
    $unreadablePageCount = 0
    $maxPageWarnings = 5
    $publishingLayouts = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $alternateCssExamples = [System.Collections.Generic.List[string]]::new()
    $xsltListViewExamples = [System.Collections.Generic.List[string]]::new()
    $scriptWebPartExamples = [System.Collections.Generic.List[string]]::new()
    $classicOptOutExamples = [System.Collections.Generic.List[string]]::new()
    $classicExperienceListExamples = [System.Collections.Generic.List[string]]::new()

    $largeListItemThreshold = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'LargeListItemCount' -DefaultValue 5000 -MinimumValue 1)
    $largeListViewRowLimitThreshold = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'LargeListViewRowLimit' -DefaultValue 5000 -MinimumValue 1)
    $checkedOutFileThreshold = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'CheckedOutFileCount' -DefaultValue 1 -MinimumValue 1)
    $fileVersionThreshold = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'FileVersionCount' -DefaultValue 50 -MinimumValue 1)
    $maxItemsForVersionScan = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxItemsForVersionScanPerLibrary' -DefaultValue 2000 -MinimumValue 1)
    $maxCheckedOutFileScan = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxItemsForCheckedOutFileScanPerLibrary' -DefaultValue 2000 -MinimumValue 1)
    $maxPublishingPageScan = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxItemsForPublishingPageScanPerLibrary' -DefaultValue 2000 -MinimumValue 1)
    $maxWebPartPageScan = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxItemsForWebPartScanPerLibrary' -DefaultValue 200 -MinimumValue 1)
    # Well-known SharePoint Server IDs: Publishing Infrastructure (site feature),
    # Publishing (web feature) and the Pages library list template.
    $publishingInfrastructureFeatureId = 'f6924d36-2fa8-4f0b-b16d-06b7250180fa'
    $publishingWebFeatureId = '94c94ca6-b32f-4da9-a9e3-1f3d343d7ecb'
    $pagesLibraryTemplateId = 850
    $sitePagesLibraryTemplateId = 119
    # The features that opt a site collection and a web out of the modern list and library experience: where one
    # is active, the lists and libraries open in the classic experience unless their own setting says otherwise.
    $classicOptOutSiteFeatureId = 'e3540c7d-6bea-403c-a224-1a12eafee4c4'
    $classicOptOutWebFeatureId = '52e14b6f-b1bb-4969-b89b-c4faa56745ef'
    # Above this size SharePoint Online does not open a workbook in the browser (10 MB by default, as in the SMAT scan).
    $largeExcelFileBytes = [double](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'LargeExcelFileSizeMB' -DefaultValue 10 -MinimumValue 0.001) * 1MB
    $maxExcelFileScan = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxItemsForExcelFileScanPerLibrary' -DefaultValue 2000 -MinimumValue 1)
    $maxAudienceScan = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxItemsForAudienceTargetingScanPerList' -DefaultValue 2000 -MinimumValue 1)
    $maxNotebookScan = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxItemsForNotebookScanPerLibrary' -DefaultValue 2000 -MinimumValue 1)
    $maxHtmlFileScan = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxItemsForHtmlFileScanPerLibrary' -DefaultValue 2000 -MinimumValue 1)
    $maxAlertRows = [int](Get-SPSNumericThreshold -Thresholds $LargeContentThresholds -Name 'MaxAlertRowsPerSite' -DefaultValue 5000 -MinimumValue 1)
    # A scan that reaches its cap leaves a count that is a lower bound: the signal is named here, and the site collection stays complete.
    $lowerBoundSignal = [System.Collections.Generic.HashSet[System.String]]::new([System.StringComparer]::Ordinal)
    # Names SharePoint provisions with a None type, in English; PermissionLevels.BuiltInNames adds localized ones.
    $builtInPermissionLevelNames = @(
        'View Only', 'Approve', 'Manage Hierarchy', 'Restricted Read', 'Restricted Interfaces for Translation',
        'Moderate', 'Records Center Web Service Submitters'
    )
    if ($PermissionLevels.Contains('BuiltInNames') -and $null -ne $PermissionLevels['BuiltInNames']) {
        $builtInPermissionLevelNames += @($PermissionLevels['BuiltInNames'] | ForEach-Object { [string]$_ })
    }
    $setQueryProperty = {
        param([object]$QueryObject, [string]$PropertyName, [object]$Value)
        if ($null -ne $QueryObject.PSObject.Properties[$PropertyName]) {
            $QueryObject.$PropertyName = $Value
        }
        else {
            $QueryObject | Add-Member -MemberType NoteProperty -Name $PropertyName -Value $Value -Force
        }
    }
    $newPagedQuery = {
        param([uint32]$RowLimit, [string]$QueryText = '')
        # Type.GetType with an assembly name that has no version and no public key token does not look in the GAC:
        # it returns $null on a farm server. -as looks among the assemblies that the SharePoint snap-in has loaded.
        $spQueryType = 'Microsoft.SharePoint.SPQuery' -as [System.Type]
        $queryObject = if ($null -ne $spQueryType) { New-Object -TypeName Microsoft.SharePoint.SPQuery } else { [PSCustomObject]@{} }
        & $setQueryProperty $queryObject 'RowLimit' $RowLimit
        & $setQueryProperty $queryObject 'ViewAttributes' "Scope='RecursiveAll'"
        if ($QueryText) {
            & $setQueryProperty $queryObject 'Query' $QueryText
        }
        & $setQueryProperty $queryObject 'ListItemCollectionPosition' $null
        return $queryObject
    }
    $getBatchItems = {
        param([object]$Batch)
        if ($null -eq $Batch) { return @() }
        if ($null -ne $Batch.PSObject.Properties['Items']) {
            return @($Batch.Items)
        }
        if ($Batch -is [System.Collections.IEnumerable] -and -not ($Batch -is [string])) {
            return @($Batch)
        }
        return @()
    }
    $getBatchPosition = {
        param([object]$Batch)
        if ($null -eq $Batch) { return $null }
        if ($null -ne $Batch.PSObject.Properties['ListItemCollectionPosition']) {
            return $Batch.ListItemCollectionPosition
        }
        return $null
    }
    $getFileIdentity = {
        param([object]$FileObject, [object]$FallbackObject)
        if ($FileObject -is [string] -and -not [string]::IsNullOrWhiteSpace($FileObject)) {
            return [string]$FileObject
        }
        if ($null -ne $FileObject) {
            if ($null -ne $FileObject.PSObject.Properties['ServerRelativeUrl'] -and $FileObject.ServerRelativeUrl) { return [string]$FileObject.ServerRelativeUrl }
            if ($null -ne $FileObject.PSObject.Properties['Url'] -and $FileObject.Url) { return [string]$FileObject.Url }
            if ($null -ne $FileObject.PSObject.Properties['UniqueId'] -and $FileObject.UniqueId) { return [string]$FileObject.UniqueId }
            if ($null -ne $FileObject.PSObject.Properties['Name'] -and $FileObject.Name) { return [string]$FileObject.Name }
        }
        if ($null -ne $FallbackObject) {
            if ($null -ne $FallbackObject.PSObject.Properties['Url'] -and $FallbackObject.Url) { return [string]$FallbackObject.Url }
            if ($null -ne $FallbackObject.PSObject.Properties['ServerRelativeUrl'] -and $FallbackObject.ServerRelativeUrl) { return [string]$FallbackObject.ServerRelativeUrl }
            if ($null -ne $FallbackObject.PSObject.Properties['Name'] -and $FallbackObject.Name) { return [string]$FallbackObject.Name }
        }
        return $null
    }
    # Keeps a checked-out file of a library, up to the cap. A file that is kept already is not counted twice (the CheckedOutFiles of
    # the list and the query find the same files), and a new file that the cap leaves out gives $false.
    $addCheckedOutFile = {
        param([System.Collections.Generic.HashSet[string]]$Key, [string]$FileKey, [int]$Cap)
        if ([string]::IsNullOrWhiteSpace($FileKey) -or $Key.Contains($FileKey)) {
            return $true
        }
        if ($Key.Count -ge $Cap) {
            return $false
        }
        [void]$Key.Add($FileKey)
        return $true
    }

    try {
        $signals.SandboxSolutions = @($Site.Solutions).Count
    }
    catch {
        $signals.CustomizationInventoryComplete = $false
        Write-Warning -Message "Could not read sandbox solutions for site collection '$($Site.Url)': $($_.Exception.Message)"
    }

    try {
        # The flags are read with Get-SPSPropertyValue so that an exception of the getter reaches this
        # block: PowerShell turns it into $null when the property is read the usual way, and a site
        # collection whose lock could not be read looked like one with no lock information.
        $readLocked = $null
        $isNoAccess = $false
        try {
            $readLocked = Get-SPSPropertyValue -InputObject $Site -Name 'ReadLocked'
            $isNoAccess = $null -ne $readLocked -and [bool]$readLocked
        }
        catch {
            # SharePoint refuses every read of a site collection that is locked with NoAccess, its lock
            # flags included: they raise "Access to this Web site has been blocked" (0x81020071). That error
            # is the lock. IsReadLocked still reads on such a site and says the same, whichever error the
            # flag raised. Any other error is a flag that could not be read: it is reported as such below.
            $readLockedError = $_
            $isReadLocked = $false
            try {
                $isReadLocked = [bool](Get-SPSPropertyValue -InputObject $Site -Name 'IsReadLocked')
            }
            catch {
                Write-Verbose -Message "IsReadLocked could not be read for site collection '$($Site.Url)': $($_.Exception.Message)"
            }
            if (-not ($isReadLocked -or (Test-SPSBlockedAccessException -Exception $readLockedError.Exception))) {
                throw $readLockedError
            }
            $isNoAccess = $true
        }

        if ($isNoAccess) {
            $lockState = 'NoAccess'
        }
        else {
            $writeLocked = Get-SPSPropertyValue -InputObject $Site -Name 'WriteLocked'
            $readOnly = Get-SPSPropertyValue -InputObject $Site -Name 'ReadOnly'

            # From the most to the least restrictive: SharePoint also sets WriteLocked on a read-only site collection.
            $lockState = 'Unknown'
            if ($null -ne $readOnly -and [bool]$readOnly) {
                $lockState = 'ReadOnly'
            }
            elseif ($null -ne $writeLocked -and [bool]$writeLocked) {
                $lockState = 'NoAdditions'
            }
            elseif ($null -ne $readLocked -and $null -ne $writeLocked -and $null -ne $readOnly) {
                $lockState = 'Unlock'
            }
        }

        $signals.SiteLockState = $lockState
        $signals.IsLockedSite = -not (
            $lockState.Equals('Unlock', [System.StringComparison]::OrdinalIgnoreCase) -or
            $lockState.Equals('Unknown', [System.StringComparison]::OrdinalIgnoreCase))
        $signals.HasNoAccessLock = $lockState.Equals('NoAccess', [System.StringComparison]::OrdinalIgnoreCase)
    }
    catch {
        $signals.CustomizationInventoryComplete = $false
        $signals.SiteLockState = 'Unknown'
        Write-Warning -Message "Could not read lock state for site collection '$($Site.Url)': $($_.Exception.Message)"
    }

    $customFeatureSet = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]$CustomFeatureId, [System.StringComparer]::OrdinalIgnoreCase)
    $fullTrustFeatureSet = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]$FullTrustFeatureId, [System.StringComparer]::OrdinalIgnoreCase)

    # Site-scoped features live on the site collection, not on any web. Inspect them once
    # here so a full-trust WSP that ships a Site-scope feature is not missed (SPWeb.Features
    # below only covers Web-scope features). Every custom feature is listed, so the scan does not stop at
    # the first one: the features that a site collection activates are part of the report.
    if ($customFeatureSet.Count -gt 0 -or $fullTrustFeatureSet.Count -gt 0) {
        try {
            foreach ($feature in $Site.Features) {
                $featureId = $feature.DefinitionId.ToString()
                $isCustomFeature = $customFeatureSet.Contains($featureId)
                $isFullTrustFeature = $fullTrustFeatureSet.Contains($featureId)
                if ($isCustomFeature) { $signals.UsesCustomFarmFeature = $true }
                if ($isFullTrustFeature) { $signals.UsesFullTrustCode = $true }
                if ($isCustomFeature -or $isFullTrustFeature) {
                    Add-SPSCustomFeatureActivation -Table $customFeatureTable -FeatureId $featureId.ToLowerInvariant() -Scope 'Site' -IsFullTrust $isFullTrustFeature
                }
            }
        }
        catch {
            $signals.CustomizationInventoryComplete = $false
            Write-Warning -Message "Could not read site-scoped features for site collection '$($Site.Url)': $($_.Exception.Message)"
        }
    }

    try {
        $signals.PublishingInfrastructureEnabled = Test-SPSFeatureActivated -Feature $Site.Features -FeatureId $publishingInfrastructureFeatureId
    }
    catch {
        $signals.CustomizationInventoryComplete = $false
        Write-Warning -Message "Could not read the publishing infrastructure feature for site collection '$($Site.Url)': $($_.Exception.Message)"
    }

    try {
        if (Test-SPSFeatureActivated -Feature $Site.Features -FeatureId $classicOptOutSiteFeatureId) {
            $signals.ClassicExperienceOptOutCount++
            $classicOptOutExamples.Add(('{0} (site collection)' -f $Site.Url))
        }
    }
    catch {
        $signals.CustomizationInventoryComplete = $false
        Write-Warning -Message "Could not read the modern experience opt-out feature for site collection '$($Site.Url)': $($_.Exception.Message)"
    }

    try {
        $siteWebs = $Site.AllWebs
        if ($null -eq $siteWebs) {
            throw "The web collection is unavailable for '$($Site.Url)'."
        }
        foreach ($web in $siteWebs) {
            try {
                try {
                    $webContentTypes = $web.ContentTypes
                    if ($null -eq $webContentTypes) {
                        throw "Content-type definitions are unavailable on '$($web.Url)'."
                    }
                    foreach ($contentType in $webContentTypes) {
                        $record = ConvertTo-SPSContentTypeRecord -ContentType $contentType -SiteUrl $Site.Url -WebUrl $web.Url -Scope Web
                        $contentTypes.Add($record)
                        [void]$contentTypeIds.Add($record.ContentTypeId)
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    $signals.ContentTypeInventoryComplete = $false
                    Write-Warning -Message "Content-type definitions could not be fully read on '$($web.Url)': $($_.Exception.Message)"
                }

                try {
                    $isAppWeb = $false
                    if ($null -ne $web.PSObject.Properties['IsAppWeb'] -and $null -ne $web.IsAppWeb) {
                        $isAppWeb = [bool]$web.IsAppWeb
                    }
                    elseif ($null -ne $web.PSObject.Properties['WebTemplate'] -and $web.WebTemplate) {
                        $isAppWeb = ([string]$web.WebTemplate).Equals('APP', [System.StringComparison]::OrdinalIgnoreCase)
                    }

                    if ($isAppWeb) {
                        $signals.AppWebCount++
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read app-web state on '$($web.Url)': $($_.Exception.Message)"
                }

                try {
                    if (-not $isAppWeb) {
                        $webPlace = Get-SPSWebDepth -SiteUrl $Site.Url -WebUrl $web.Url
                        if ($null -eq $webPlace) {
                            throw "The web is not below site collection '$($Site.Url)'."
                        }
                        if ($webPlace.Depth -gt 0) {
                            $subsites.Add($webPlace)
                        }
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not place web '$($web.Url)' in the structure of the site collection: $($_.Exception.Message)"
                }

                try {
                    $webAppInstances = @(Get-SPAppInstance -Web $web -ErrorAction Stop)
                    foreach ($appInstance in $webAppInstances) {
                        if ($null -eq $appInstance) {
                            continue
                        }

                        $signals.AppInstanceCount++
                        if ($appInstanceExamples.Count -ge 5) {
                            continue
                        }

                        $appName = ''
                        foreach ($propertyName in @('Title', 'DisplayName', 'AppPrincipalTitle', 'ProductTitle', 'Name')) {
                            if ($null -ne $appInstance.PSObject.Properties[$propertyName] -and $appInstance.$propertyName) {
                                $appName = [string]$appInstance.$propertyName
                                break
                            }
                        }
                        if ([string]::IsNullOrWhiteSpace($appName) -and
                            $null -ne $appInstance.PSObject.Properties['AppId'] -and $appInstance.AppId) {
                            $appName = [string]$appInstance.AppId
                        }
                        if ([string]::IsNullOrWhiteSpace($appName)) {
                            $appName = 'Unknown app instance'
                        }

                        $appInstanceExamples.Add(('{0} ({1})' -f $appName, $web.Url))
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read app instances on '$($web.Url)': $($_.Exception.Message)"
                }

                $isPublishingWeb = $false
                try {
                    $isPublishingWeb = Test-SPSFeatureActivated -Feature $web.Features -FeatureId $publishingWebFeatureId
                    if ($isPublishingWeb) {
                        $signals.PublishingWebCount++
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read the publishing feature on '$($web.Url)': $($_.Exception.Message)"
                }

                try {
                    if (Test-SPSFeatureActivated -Feature $web.Features -FeatureId $classicOptOutWebFeatureId) {
                        $signals.ClassicExperienceOptOutCount++
                        if ($classicOptOutExamples.Count -lt 5) {
                            $classicOptOutExamples.Add(('{0} (web)' -f $web.Url))
                        }
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read the modern experience opt-out feature on '$($web.Url)': $($_.Exception.Message)"
                }

                # The pages whose web parts are read for script: the home page, and the pages of the Site Pages and
                # Pages libraries, each one once.
                $webPartPages = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
                try {
                    $welcomePage = [string](Get-SPSPropertyValue -InputObject $web.RootFolder -Name 'WelcomePage')
                    if (-not [string]::IsNullOrWhiteSpace($welcomePage)) {
                        $welcomeFile = $web.GetFile($welcomePage)
                        $welcomeUrl = [string](Get-SPSPropertyValue -InputObject $welcomeFile -Name 'ServerRelativeUrl')
                        # Read strictly: a getter that fails must not leave the home page out of the scan unnoticed.
                        $welcomeExists = $true
                        if ($null -ne $welcomeFile.PSObject.Properties['Exists']) {
                            $welcomeExists = [bool](Get-SPSPropertyValue -InputObject $welcomeFile -Name 'Exists')
                        }
                        if ($welcomeExists -and -not [string]::IsNullOrWhiteSpace($welcomeUrl)) {
                            $webPartPages[$welcomeUrl] = $welcomeFile
                        }
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read the home page of web '$($web.Url)': $($_.Exception.Message)"
                }

                try {
                    # A getter failure surfaces as $null, so an unreadable collection must not look empty.
                    $rootFiles = $web.Files
                    if ($null -eq $rootFiles) {
                        throw "The root file collection is unavailable on '$($web.Url)'."
                    }
                    # A My Site host is told by its template, and only its root web has the profile page.
                    $isMySiteHostRoot = $false
                    if ([bool](Get-SPSPropertyValue -InputObject $web -Name 'IsRootWeb')) {
                        $isMySiteHostRoot = [string](Get-SPSPropertyValue -InputObject $web -Name 'WebTemplate') -eq 'SPSMSITEHOST'
                    }
                    foreach ($rootFile in $rootFiles) {
                        try {
                            if (-not (Test-SPSCustomizedPageFile -File $rootFile)) {
                                continue
                            }

                            $signals.CustomizedPageCount++
                            $pageIdentity = [string](& $getFileIdentity $rootFile $null)
                            if (-not [string]::IsNullOrWhiteSpace($pageIdentity) -and $customizedPageExamples.Count -lt 5) {
                                $customizedPageExamples.Add($pageIdentity)
                            }

                            # The profile page of a My Site host: SharePoint Online cannot customize its own.
                            if ($isMySiteHostRoot -and ($pageIdentity -split '/')[-1] -eq 'Person.aspx') {
                                $signals.CustomizedProfilePageCount++
                                $customizedProfilePageExamples.Add($pageIdentity)
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            $fileLabel = [string](& $getFileIdentity $rootFile $null)
                            if ([string]::IsNullOrWhiteSpace($fileLabel)) {
                                $fileLabel = 'an unidentified file'
                            }
                            Write-Warning -Message "Could not read the customized page status of '$fileLabel' at the root of '$($web.Url)': $($_.Exception.Message)"
                        }
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read customized pages at the root of '$($web.Url)': $($_.Exception.Message)"
                }

                try {
                    $isRootWeb = $web.IsRootWeb
                    $hasUniqueDefinitions = $web.HasUniqueRoleDefinitions
                    if ($null -eq $isRootWeb -or $null -eq $hasUniqueDefinitions) {
                        throw "The permission level ownership could not be read on '$($web.Url)'."
                    }

                    # A web that inherits its permission levels shares its parent's, so only owners are read.
                    if ($isRootWeb -or $hasUniqueDefinitions) {
                        $roleDefinitions = $web.RoleDefinitions
                        if ($null -eq $roleDefinitions) {
                            throw "The permission levels are unavailable on '$($web.Url)'."
                        }
                        foreach ($roleDefinition in $roleDefinitions) {
                            try {
                                if (-not (Test-SPSCustomPermissionLevel -RoleDefinition $roleDefinition -BuiltInName $builtInPermissionLevelNames)) {
                                    continue
                                }

                                $levelName = [string]$roleDefinition.Name
                                if ($customPermissionLevels.Add($levelName) -and $customPermissionLevelExamples.Count -lt 5) {
                                    $customPermissionLevelExamples.Add(('{0} ({1})' -f $levelName, $web.Url))
                                }
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                Write-Warning -Message "Could not classify a permission level on '$($web.Url)': $($_.Exception.Message)"
                            }
                        }
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read the permission levels on '$($web.Url)': $($_.Exception.Message)"
                }

                # SharePoint 2010 platform: classic workflow associations at web and list scope.
                # Keep definition counts tied to active associations only, but include historical
                # associations for running-instance totals because previous versions can still run.
                $allWebWorkflowAssociations = @($web.WorkflowAssociations)
                $webWorkflowAssociations = @(Get-SPSActiveWorkflowAssociations -WorkflowAssociations $allWebWorkflowAssociations)
                $signals.Workflow2010Count += $webWorkflowAssociations.Count
                # Each association is read once: the total and its row have the same number, even when instances start or finish during the scan.
                $webRunningInstance = [System.Collections.Generic.List[int]]::new()
                foreach ($association in $allWebWorkflowAssociations) {
                    $running = [System.Int32](Get-SPSWorkflowAssociationRunningCount -WorkflowAssociations @($association))
                    $webRunningInstance.Add($running)
                    $signals.Workflow2010RunningInstanceCount += $running
                }
                # The rows only describe the counts above: a row that cannot be built never changes them.
                try {
                    for ($index = 0; $index -lt $allWebWorkflowAssociations.Count; $index++) {
                        $association = $allWebWorkflowAssociations[$index]
                        if ($null -eq $association) {
                            continue
                        }
                        if (-not (Add-SPSWorkflowAssociationRow -Table $workflowTable -Association $association -ActiveAssociation $webWorkflowAssociations -RunningInstance $webRunningInstance[$index] -SiteUrl ([System.String]$Site.Url) -WebUrl ([System.String]$web.Url) -Scope Web -MaximumPreviousVersion $maxWorkflowPreviousVersion)) {
                            $workflowRowsLeftOut = $true
                        }
                    }
                }
                catch {
                    if (-not $workflowRowError) {
                        $workflowRowError = $_.Exception.Message
                    }
                }

                try {
                    $webLists = $web.Lists
                    if ($null -eq $webLists) {
                        throw "The list collection is unavailable on '$($web.Url)'."
                    }
                    foreach ($list in $webLists) {
                        try {
                            $listContentTypes = $list.ContentTypes
                            if ($null -eq $listContentTypes) {
                                throw "Content-type bindings are unavailable on list '$($list.Title)'."
                            }
                            foreach ($contentType in $listContentTypes) {
                                $record = ConvertTo-SPSContentTypeRecord -ContentType $contentType -SiteUrl $Site.Url -WebUrl $web.Url -Scope List -ListTitle $list.Title -ListUrl $list.RootFolder.ServerRelativeUrl
                                $contentTypes.Add($record)
                                $signals.ListContentTypeBindingCount++
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            $signals.ContentTypeInventoryComplete = $false
                            Write-Warning -Message "Content-type bindings could not be fully read on list '$($list.Title)' in '$($web.Url)': $($_.Exception.Message)"
                        }

                        $allListWorkflowAssociations = @($list.WorkflowAssociations)
                        $listWorkflowAssociations = @(Get-SPSActiveWorkflowAssociations -WorkflowAssociations $allListWorkflowAssociations)
                        $signals.Workflow2010Count += $listWorkflowAssociations.Count
                        $listRunningInstance = [System.Collections.Generic.List[int]]::new()
                        foreach ($association in $allListWorkflowAssociations) {
                            $running = [System.Int32](Get-SPSWorkflowAssociationRunningCount -WorkflowAssociations @($association))
                            $listRunningInstance.Add($running)
                            $signals.Workflow2010RunningInstanceCount += $running
                        }
                        try {
                            for ($index = 0; $index -lt $allListWorkflowAssociations.Count; $index++) {
                                $association = $allListWorkflowAssociations[$index]
                                if ($null -eq $association) {
                                    continue
                                }
                                if (-not (Add-SPSWorkflowAssociationRow -Table $workflowTable -Association $association -ActiveAssociation $listWorkflowAssociations -RunningInstance $listRunningInstance[$index] -SiteUrl ([System.String]$Site.Url) -WebUrl ([System.String]$web.Url) -Scope List -ListTitle ([System.String]$list.Title) -ListUrl ([System.String]$list.RootFolder.ServerRelativeUrl) -MaximumPreviousVersion $maxWorkflowPreviousVersion)) {
                                    $workflowRowsLeftOut = $true
                                }
                            }
                        }
                        catch {
                            if (-not $workflowRowError) {
                                $workflowRowError = $_.Exception.Message
                            }
                        }

                        # Count only custom event receivers. Out-of-the-box lists carry many
                        # native receivers from Microsoft assemblies that are not a migration
                        # concern; counting them inflates the score and wrongly promotes stock sites.
                        # A receiver of an assembly that the operator ignores (an antivirus, a backup agent)
                        # is counted apart: it stays in the rows of the event receiver report, marked Ignored.
                        foreach ($receiver in $list.EventReceivers) {
                            if (Test-SPSCustomAssembly -Assembly $receiver.Assembly) {
                                $receiverIgnored = Test-SPSEventReceiverAssemblyIgnored -Assembly $receiver.Assembly -Pattern $ignoredAssemblyPattern
                                if ($receiverIgnored) {
                                    $signals.IgnoredEventReceivers++
                                }
                                else {
                                    $signals.EventReceivers++
                                }
                                $assemblyTotal = $null
                                if (-not $receiverAssemblyTotal.TryGetValue([System.String]$receiver.Assembly, [ref]$assemblyTotal)) {
                                    $assemblyTotal = [PSCustomObject]@{ Assembly = [System.String]$receiver.Assembly; ReceiverCount = 0; Ignored = [System.Boolean]$receiverIgnored }
                                    $receiverAssemblyTotal.Add([System.String]$receiver.Assembly, $assemblyTotal)
                                }
                                $assemblyTotal.ReceiverCount++
                                # The detail only describes the count: a receiver that cannot be grouped never changes it, and ends the detail of the site.
                                if (-not $eventReceiverDetailError) {
                                    try {
                                        if (-not (Add-SPSEventReceiverClass -Table $eventReceiverTable -Receiver $receiver -List $list -MaximumGroup $maxEventReceiverGroup -Ignored $receiverIgnored)) {
                                            $eventReceiverGroupsLeftOut = $true
                                        }
                                    }
                                    catch {
                                        $eventReceiverDetailError = $_.Exception.Message
                                    }
                                }
                            }
                        }

                        # InfoPath forms use an XMLForm library or _ipfs_* root-folder markers.
                        $listTitle = $list.Title
                        try {
                            if ([string]$list.BaseTemplate -eq 'XMLForm') {
                                $signals.InfoPathFormCount++
                            }
                            else {
                                $listProperties = $list.RootFolder.Properties
                                if ($listProperties -and $listProperties.ContainsKey('_ipfs_infopathenabled') -and
                                    [string]$listProperties['_ipfs_infopathenabled'] -eq 'True') {
                                    $signals.InfoPathFormCount++
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read InfoPath state on list '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        try {
                            $irmEnabled = $false
                            $irmEnabledProperty = $list.PSObject.Properties['IrmEnabled']
                            if ($null -ne $irmEnabledProperty -and $null -ne $list.IrmEnabled) {
                                $irmEnabled = [bool]$list.IrmEnabled
                            }
                            elseif ($null -ne $list.PSObject.Properties['InformationRightsManagementSettings'] -and
                                $null -ne $list.InformationRightsManagementSettings) {
                                $irmSettings = $list.InformationRightsManagementSettings
                                if ($null -ne $irmSettings.PSObject.Properties['IrmEnabled'] -and
                                    $null -ne $irmSettings.IrmEnabled) {
                                    $irmEnabled = [bool]$irmSettings.IrmEnabled
                                }
                                elseif ($null -ne $irmSettings.PSObject.Properties['Enable'] -and
                                    $null -ne $irmSettings.Enable) {
                                    $irmEnabled = [bool]$irmSettings.Enable
                                }
                            }

                            if ($irmEnabled) {
                                $signals.IrmEnabledListCount++
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read IRM state on list '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        $listItemCount = $null
                        try {
                            if ($null -eq $list.PSObject.Properties['ItemCount']) {
                                throw "List item count is unavailable on '$listTitle'."
                            }
                            $listItemCount = [int]$list.ItemCount
                            if ($listItemCount -ge $largeListItemThreshold) {
                                $signals.LargeListCount++
                                if ($largeListExamples.Count -lt 5) {
                                    $largeListExamples.Add(('{0} ({1})' -f $listTitle, $listItemCount))
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read list item count on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        try {
                            $views = $list.Views
                            if ($null -eq $views) {
                                throw "List views are unavailable on '$listTitle'."
                            }
                            if ($null -ne $listItemCount -and $listItemCount -ge $largeListItemThreshold) {
                                foreach ($view in $views) {
                                    $rowLimit = 0
                                    if ($null -ne $view.PSObject.Properties['RowLimit'] -and $null -ne $view.RowLimit) {
                                        $rowLimit = [int]$view.RowLimit
                                    }
                                    if ($rowLimit -ge $largeListViewRowLimitThreshold) {
                                        $signals.LargeListViewCount++
                                        if ($largeListViewExamples.Count -lt 5) {
                                            $viewTitle = if ($view.PSObject.Properties['Title']) { [string]$view.Title } else { 'Unnamed view' }
                                            $largeListViewExamples.Add(('{0}/{1} ({2})' -f $listTitle, $viewTitle, $rowLimit))
                                        }
                                    }
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read list views on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        # Two reasons for a list to fall back to the classic experience: it is forced to it, and its views
                        # render with a customized XSLT. The system lists are left out, nobody browses them.
                        $isHiddenList = $false
                        try {
                            $isHiddenList = [bool](Get-SPSPropertyValue -InputObject $list -Name 'Hidden')
                            if (-not $isHiddenList) {
                                # A farm whose SharePoint has no modern experience has no such setting: the list is not forced.
                                $listExperience = [string](Get-SPSPropertyValue -InputObject $list -Name 'ListExperienceOptions')
                                if ($listExperience -eq 'ClassicExperience' -or $listExperience -eq '2') {
                                    $signals.ClassicExperienceListCount++
                                    if ($classicExperienceListExamples.Count -lt 5) {
                                        $classicExperienceListExamples.Add(('{0} ({1})' -f $listTitle, $list.RootFolder.ServerRelativeUrl))
                                    }
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read the list experience on list '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        try {
                            if (-not $isHiddenList) {
                                $xsltViews = $list.Views
                                if ($null -eq $xsltViews) {
                                    throw "List views are unavailable on '$listTitle'."
                                }
                                foreach ($xsltView in $xsltViews) {
                                    # A personal view belongs to one user, and a hidden view is the one in which a web part keeps its
                                    # settings (a blog has a dozen): neither is a view that somebody chooses and browses.
                                    if ([bool](Get-SPSPropertyValue -InputObject $xsltView -Name 'PersonalView') -or [bool](Get-SPSPropertyValue -InputObject $xsltView -Name 'Hidden')) {
                                        continue
                                    }
                                    if (Test-SPSXsltListView -View $xsltView) {
                                        $signals.XsltListViewCount++
                                        if ($xsltListViewExamples.Count -lt 5) {
                                            $xsltViewTitle = if ($xsltView.PSObject.Properties['Title']) { [string]$xsltView.Title } else { 'Unnamed view' }
                                            $xsltListViewExamples.Add(('{0}/{1}' -f $listTitle, $xsltViewTitle))
                                        }
                                    }
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read the XSLT of the views on list '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        $isDocumentLibrary = [string]$list.BaseTemplate -eq '101' -or
                            ($null -ne $list.PSObject.Properties['BaseType'] -and [string]$list.BaseType -eq 'DocumentLibrary')
                        $libraryCheckedOutKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                        # A library that has more checked-out files than the cap leaves the count a lower bound.
                        $hasUnscannedCheckedOut = $false
                        try {
                            if (-not $skipCheckedOutFile -and $null -ne $list.PSObject.Properties['CheckedOutFiles'] -and $null -ne $list.CheckedOutFiles) {
                                foreach ($checkedOutFile in @($list.CheckedOutFiles)) {
                                    if (-not (& $addCheckedOutFile $libraryCheckedOutKeys (& $getFileIdentity $checkedOutFile $null) $maxCheckedOutFileScan)) {
                                        $hasUnscannedCheckedOut = $true
                                        break
                                    }
                                }
                            }

                            if (-not $skipCheckedOutFile -and -not $hasUnscannedCheckedOut -and $isDocumentLibrary -and $null -ne $list.PSObject.Methods['GetItems']) {
                                $checkoutQuery = & $newPagedQuery -RowLimit 200 -QueryText '<Where><IsNotNull><FieldRef Name="CheckoutUser" /></IsNotNull></Where>'
                                $checkoutPosition = $null
                                do {
                                    & $setQueryProperty $checkoutQuery 'ListItemCollectionPosition' $checkoutPosition
                                    $checkoutBatch = $list.GetItems($checkoutQuery)
                                    foreach ($checkedOutItem in (& $getBatchItems $checkoutBatch)) {
                                        $itemFile = if ($null -ne $checkedOutItem.PSObject.Properties['File']) { $checkedOutItem.File } else { $null }
                                        if (-not (& $addCheckedOutFile $libraryCheckedOutKeys (& $getFileIdentity $itemFile $checkedOutItem) $maxCheckedOutFileScan)) {
                                            $hasUnscannedCheckedOut = $true
                                            break
                                        }
                                    }
                                    $checkoutPosition = & $getBatchPosition $checkoutBatch
                                    if ($libraryCheckedOutKeys.Count -ge $maxCheckedOutFileScan -and $null -ne $checkoutPosition) {
                                        $hasUnscannedCheckedOut = $true
                                    }
                                } while ($null -ne $checkoutPosition -and -not $hasUnscannedCheckedOut)
                            }
                            elseif (-not $skipCheckedOutFile -and -not $hasUnscannedCheckedOut -and $isDocumentLibrary -and $null -ne $list.PSObject.Properties['Items'] -and $null -ne $list.Items) {
                                foreach ($checkedOutItem in @($list.Items)) {
                                    $itemFile = if ($null -ne $checkedOutItem.PSObject.Properties['File']) { $checkedOutItem.File } else { $null }
                                    if ($null -eq $itemFile) { continue }
                                    $isCheckedOut = $false
                                    if ($null -ne $itemFile.PSObject.Properties['CheckOutType'] -and
                                        $null -ne $itemFile.CheckOutType -and
                                        [string]$itemFile.CheckOutType -ne '' -and
                                        [string]$itemFile.CheckOutType -ne 'None' -and
                                        [string]$itemFile.CheckOutType -ne '0') {
                                        $isCheckedOut = $true
                                    }
                                    elseif ($null -ne $itemFile.PSObject.Properties['CheckoutUser'] -and $null -ne $itemFile.CheckoutUser) {
                                        $isCheckedOut = $true
                                    }
                                    elseif ($null -ne $itemFile.PSObject.Properties['CheckOutUser'] -and $null -ne $itemFile.CheckOutUser) {
                                        $isCheckedOut = $true
                                    }
                                    elseif ($null -ne $checkedOutItem.PSObject.Properties['CheckoutUser'] -and $null -ne $checkedOutItem.CheckoutUser) {
                                        $isCheckedOut = $true
                                    }

                                    if ($isCheckedOut -and -not (& $addCheckedOutFile $libraryCheckedOutKeys (& $getFileIdentity $itemFile $checkedOutItem) $maxCheckedOutFileScan)) {
                                        $hasUnscannedCheckedOut = $true
                                        break
                                    }
                                }
                            }

                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read checked-out files on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }
                        finally {
                            $checkedOutFilesCount = $libraryCheckedOutKeys.Count
                            $signals.CheckedOutFileCount += $checkedOutFilesCount
                            if ($checkedOutFilesCount -ge $checkedOutFileThreshold -and $checkedOutFileExamples.Count -lt 5) {
                                $checkedOutFileFormat = if ($hasUnscannedCheckedOut) { '{0} (at least {1})' } else { '{0} ({1})' }
                                $checkedOutFileExamples.Add(($checkedOutFileFormat -f $listTitle, $checkedOutFilesCount))
                            }
                        }
                        if ($hasUnscannedCheckedOut) {
                            [void]$lowerBoundSignal.Add('CheckedOutFileCount')
                            Write-Warning -Message "Checked-out file scan stopped on '$listTitle' in web '$($web.Url)' after $maxCheckedOutFileScan file(s). Increase LargeContentThresholds.MaxItemsForCheckedOutFileScanPerLibrary to count more files; the count is a lower bound."
                        }

                        try {
                            if ($isDocumentLibrary -and -not $skipFileVersion) {
                                $scanCount = 0
                                $hasUnscannedItems = $false
                                if ($null -ne $list.PSObject.Methods['GetItems']) {
                                    $versionQuery = & $newPagedQuery -RowLimit 200
                                    $versionPosition = $null
                                    do {
                                        & $setQueryProperty $versionQuery 'ListItemCollectionPosition' $versionPosition
                                        $versionBatch = $list.GetItems($versionQuery)
                                        foreach ($item in (& $getBatchItems $versionBatch)) {
                                            if ($scanCount -ge $maxItemsForVersionScan) {
                                                $hasUnscannedItems = $true
                                                break
                                            }
                                            $scanCount++
                                            if ($null -eq $item.PSObject.Properties['File'] -or $null -eq $item.File) {
                                                continue
                                            }
                                            $fileVersionCount = @($item.File.Versions).Count
                                            if ($fileVersionCount -ge $fileVersionThreshold) {
                                                $signals.FileVersionCount++
                                                if ($fileVersionExamples.Count -lt 5) {
                                                    $fileUrl = & $getFileIdentity $item.File $item
                                                    $fileVersionExamples.Add(('{0} ({1})' -f $fileUrl, $fileVersionCount))
                                                }
                                            }
                                        }
                                        $versionPosition = & $getBatchPosition $versionBatch
                                        if ($scanCount -ge $maxItemsForVersionScan -and $null -ne $versionPosition) {
                                            $hasUnscannedItems = $true
                                        }
                                    } while ($null -ne $versionPosition -and $scanCount -lt $maxItemsForVersionScan)
                                }
                                else {
                                    foreach ($item in @($list.Items)) {
                                        if ($scanCount -ge $maxItemsForVersionScan) {
                                            $hasUnscannedItems = $true
                                            break
                                        }
                                        $scanCount++
                                        if ($null -eq $item.PSObject.Properties['File'] -or $null -eq $item.File) {
                                            continue
                                        }
                                        $fileVersionCount = @($item.File.Versions).Count
                                        if ($fileVersionCount -ge $fileVersionThreshold) {
                                            $signals.FileVersionCount++
                                            if ($fileVersionExamples.Count -lt 5) {
                                                $fileUrl = & $getFileIdentity $item.File $item
                                                $fileVersionExamples.Add(('{0} ({1})' -f $fileUrl, $fileVersionCount))
                                            }
                                        }
                                    }
                                }

                                if ($hasUnscannedItems) {
                                    [void]$lowerBoundSignal.Add('FileVersionCount')
                                    Write-Warning -Message "File-version scan stopped on '$listTitle' in web '$($web.Url)' after $maxItemsForVersionScan item(s). Increase LargeContentThresholds.MaxItemsForVersionScanPerLibrary to scan more items; the count is a lower bound."
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not scan file versions on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        $isPagesLibrary = $false
                        if ($isPublishingWeb) {
                            try {
                                $baseTemplate = $list.BaseTemplate
                                if ($null -eq $baseTemplate) {
                                    throw "The list template is unavailable on '$listTitle'."
                                }
                                $isPagesLibrary = [int]$baseTemplate -eq $pagesLibraryTemplateId
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                Write-Warning -Message "Could not read the list template on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                            }
                        }

                        if ($isPagesLibrary) {
                            try {
                                $pagesItemCount = $list.ItemCount
                                if ($null -eq $pagesItemCount) {
                                    $signals.CustomizationInventoryComplete = $false
                                    Write-Warning -Message "The item count is unavailable on Pages library '$listTitle' in web '$($web.Url)'; PublishingPageCount may be understated."
                                }
                                else {
                                    $signals.PublishingPageCount += [int]$pagesItemCount
                                }

                                # Files only (FSObjType 0) and just the layout column keep the scan light.
                                $pageQuery = & $newPagedQuery -RowLimit 200 -QueryText '<Where><Eq><FieldRef Name="FSObjType" /><Value Type="Integer">0</Value></Eq></Where>'
                                & $setQueryProperty $pageQuery 'ViewFields' '<FieldRef Name="PublishingPageLayout" />'
                                & $setQueryProperty $pageQuery 'ViewFieldsOnly' $true
                                $pageScanCount = 0
                                $pagesWithLayout = 0
                                $hasUnscannedPages = $false
                                $pagePosition = $null
                                do {
                                    & $setQueryProperty $pageQuery 'ListItemCollectionPosition' $pagePosition
                                    $pageBatch = $list.GetItems($pageQuery)
                                    foreach ($pageItem in (& $getBatchItems $pageBatch)) {
                                        if ($pageScanCount -ge $maxPublishingPageScan) {
                                            $hasUnscannedPages = $true
                                            break
                                        }
                                        $pageScanCount++
                                        $layoutIdentity = ConvertTo-SPSPageLayoutIdentity -LayoutValue $pageItem['PublishingPageLayout']
                                        if ($null -eq $layoutIdentity) {
                                            continue
                                        }
                                        $pagesWithLayout++
                                        if ($publishingLayouts.ContainsKey($layoutIdentity.Key)) {
                                            $publishingLayouts[$layoutIdentity.Key].PageCount++
                                        }
                                        else {
                                            $publishingLayouts[$layoutIdentity.Key] = [PSCustomObject]@{ Name = $layoutIdentity.Name; PageCount = 1 }
                                        }
                                    }
                                    $pagePosition = & $getBatchPosition $pageBatch
                                    if ($pageScanCount -ge $maxPublishingPageScan -and $null -ne $pagePosition) {
                                        $hasUnscannedPages = $true
                                    }
                                } while ($null -ne $pagePosition -and $pageScanCount -lt $maxPublishingPageScan)

                                if ($hasUnscannedPages) {
                                    [void]$lowerBoundSignal.Add('PublishingPageLayoutCount')
                                    Write-Warning -Message "Publishing page layout scan stopped on '$listTitle' in web '$($web.Url)' after $maxPublishingPageScan item(s). Increase LargeContentThresholds.MaxItemsForPublishingPageScanPerLibrary to scan more pages; the count is a lower bound."
                                }
                                # A failed field read comes back as $null, so a library where no page reports a layout is suspect.
                                if ($pageScanCount -gt 0 -and $pagesWithLayout -eq 0) {
                                    $signals.CustomizationInventoryComplete = $false
                                    Write-Warning -Message "No page layout could be read from the $pageScanCount page(s) scanned on '$listTitle' in web '$($web.Url)'; PublishingPageLayoutCount may be understated."
                                }
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                Write-Warning -Message "Could not scan publishing pages on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                            }
                        }

                        # The pages of the Site Pages and Pages libraries are read for script, up to the cap of each library. A
                        # Pages library is told by its template, so that one that a web keeps after its publishing feature was
                        # deactivated is read too.
                        $listTemplateText = [string]$list.BaseTemplate
                        if ($listTemplateText -eq [string]$pagesLibraryTemplateId -or $listTemplateText -eq [string]$sitePagesLibraryTemplateId -or $listTemplateText -eq 'WebPageLibrary') {
                            try {
                                # Pages only (an .aspx file): the folders, images and other files of the library are no page.
                                $webPartPageQuery = & $newPagedQuery -RowLimit 200 -QueryText '<Where><And><Eq><FieldRef Name="FSObjType" /><Value Type="Integer">0</Value></Eq><Eq><FieldRef Name="File_x0020_Type" /><Value Type="Text">aspx</Value></Eq></And></Where>'
                                & $setQueryProperty $webPartPageQuery 'ViewFields' '<FieldRef Name="FileRef" />'
                                & $setQueryProperty $webPartPageQuery 'ViewFieldsOnly' $true
                                # The file type column is not indexed; an override lets farm administrators pass the list view threshold.
                                & $setQueryProperty $webPartPageQuery 'QueryThrottleMode' 'Override'
                                $webPartPageScanCount = 0
                                $hasUnscannedWebParts = $false
                                $webPartPagePosition = $null
                                do {
                                    & $setQueryProperty $webPartPageQuery 'ListItemCollectionPosition' $webPartPagePosition
                                    $webPartPageBatch = $list.GetItems($webPartPageQuery)
                                    foreach ($webPartPageItem in (& $getBatchItems $webPartPageBatch)) {
                                        if ($webPartPageScanCount -ge $maxWebPartPageScan) {
                                            $hasUnscannedWebParts = $true
                                            break
                                        }
                                        $webPartPageScanCount++
                                        # A page that cannot be read is an error, not a page left out: the catch below marks the collection partial.
                                        $webPartPageFile = Get-SPSPropertyValue -InputObject $webPartPageItem -Name 'File'
                                        if ($null -eq $webPartPageFile) {
                                            throw "The file of a page is unavailable on '$listTitle'."
                                        }
                                        $webPartPageUrl = [string](& $getFileIdentity $webPartPageFile $webPartPageItem)
                                        if ([string]::IsNullOrWhiteSpace($webPartPageUrl)) {
                                            throw "The address of a page could not be read on '$listTitle'."
                                        }
                                        if (-not $webPartPages.ContainsKey($webPartPageUrl)) {
                                            $webPartPages[$webPartPageUrl] = $webPartPageFile
                                        }
                                    }
                                    $webPartPagePosition = & $getBatchPosition $webPartPageBatch
                                    if ($webPartPageScanCount -ge $maxWebPartPageScan -and $null -ne $webPartPagePosition) {
                                        $hasUnscannedWebParts = $true
                                    }
                                } while ($null -ne $webPartPagePosition -and $webPartPageScanCount -lt $maxWebPartPageScan)

                                if ($hasUnscannedWebParts) {
                                    [void]$lowerBoundSignal.Add('ScriptWebPartCount')
                                    Write-Warning -Message "Web part scan stopped on '$listTitle' in web '$($web.Url)' after $maxWebPartPageScan page(s). Increase LargeContentThresholds.MaxItemsForWebPartScanPerLibrary to read more pages; the count is a lower bound."
                                }
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                Write-Warning -Message "Could not list the pages of '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                            }
                        }

                        try {
                            # The alias says e-mail is enabled (CanReceiveEmail only says the type supports it).
                            # A null alias is valid, so read it strictly to tell it from a failed read.
                            $emailAlias = Get-SPSPropertyValue -InputObject $list -Name 'EmailAlias'
                            if (-not [string]::IsNullOrWhiteSpace([string]$emailAlias)) {
                                $signals.EmailEnabledListCount++
                                if ($emailEnabledListExamples.Count -lt 5) {
                                    $emailEnabledListExamples.Add(('{0} ({1})' -f $listTitle, $list.RootFolder.ServerRelativeUrl))
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read the incoming e-mail setting on list '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        try {
                            $managedMetadataRecord = ConvertTo-SPSManagedMetadataListRecord -List $list -SiteUrl $Site.Url -WebUrl $web.Url
                            if ($null -ne $managedMetadataRecord) {
                                $managedMetadataLists.Add($managedMetadataRecord)
                                $signals.ManagedMetadataColumnCount += $managedMetadataRecord.ManagedMetadataColumnCount
                                foreach ($termSetId in ($managedMetadataRecord.TermSetIds -split '; ')) {
                                    if ($termSetId) {
                                        [void]$managedMetadataTermSets.Add($termSetId)
                                    }
                                }
                                if ($managedMetadataExamples.Count -lt 5) {
                                    $managedMetadataExamples.Add(('{0} ({1})' -f $listTitle, ($managedMetadataRecord.ManagedMetadataColumns -replace '; ', ', ')))
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read the managed metadata columns on list '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        try {
                            if (Test-SPSExternalList -List $list) {
                                # Count the list before reading its binding: an unreadable binding must not hide a blocking signal.
                                $externalListCount++
                                $externalListExample = '{0} (binding unreadable)' -f $listTitle
                                try {
                                    $externalListRecord = ConvertTo-SPSExternalListRecord -List $list -SiteUrl $Site.Url -WebUrl $web.Url
                                    $externalLists.Add($externalListRecord)
                                    $externalListExample = '{0} ({1}.{2})' -f $listTitle, $externalListRecord.EntityNamespace, $externalListRecord.Entity
                                }
                                catch {
                                    $signals.CustomizationInventoryComplete = $false
                                    Write-Warning -Message "Could not read the external data source of list '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                                }
                                if ($externalListExamples.Count -lt 5) {
                                    $externalListExamples.Add($externalListExample)
                                }
                            }
                        }
                        catch {
                            $signals.CustomizationInventoryComplete = $false
                            Write-Warning -Message "Could not read the external data source of list '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                        }

                        if ($ScanHtmlFile -and -not $skipHtmlFile -and $isDocumentLibrary -and [string]$list.RootFolder.ServerRelativeUrl -notmatch '/_catalogs/') {
                            try {
                                $htmlQuery = & $newPagedQuery -RowLimit 200 -QueryText '<Where><Or><Eq><FieldRef Name="File_x0020_Type" /><Value Type="Text">htm</Value></Eq><Eq><FieldRef Name="File_x0020_Type" /><Value Type="Text">html</Value></Eq></Or></Where>'
                                & $setQueryProperty $htmlQuery 'ViewFields' '<FieldRef Name="FileRef" />'
                                & $setQueryProperty $htmlQuery 'ViewFieldsOnly' $true
                                # The file type column is not indexed; an override lets farm administrators pass the list view threshold.
                                & $setQueryProperty $htmlQuery 'QueryThrottleMode' 'Override'
                                $htmlScanCount = 0
                                $hasUnscannedHtml = $false
                                $htmlPosition = $null
                                do {
                                    & $setQueryProperty $htmlQuery 'ListItemCollectionPosition' $htmlPosition
                                    $htmlBatch = $list.GetItems($htmlQuery)
                                    foreach ($htmlItem in (& $getBatchItems $htmlBatch)) {
                                        if ($htmlScanCount -ge $maxHtmlFileScan) {
                                            $hasUnscannedHtml = $true
                                            break
                                        }
                                        $htmlScanCount++
                                        $signals.HtmlFileCount++
                                        if ($htmlFileExamples.Count -lt 5) {
                                            $htmlIdentity = [string](& $getFileIdentity $htmlItem.File $htmlItem)
                                            if (-not [string]::IsNullOrWhiteSpace($htmlIdentity)) {
                                                $htmlFileExamples.Add($htmlIdentity)
                                            }
                                        }
                                    }
                                    $htmlPosition = & $getBatchPosition $htmlBatch
                                    if ($htmlScanCount -ge $maxHtmlFileScan -and $null -ne $htmlPosition) {
                                        $hasUnscannedHtml = $true
                                    }
                                } while ($null -ne $htmlPosition -and $htmlScanCount -lt $maxHtmlFileScan)

                                if ($hasUnscannedHtml) {
                                    [void]$lowerBoundSignal.Add('HtmlFileCount')
                                    Write-Warning -Message "HTML file scan stopped on '$listTitle' in web '$($web.Url)' after $maxHtmlFileScan file(s). Increase LargeContentThresholds.MaxItemsForHtmlFileScanPerLibrary to count more files; the count is a lower bound."
                                }
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                Write-Warning -Message "Could not scan HTML files on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                            }
                        }

                        if (-not $skipLargeExcelFile -and $isDocumentLibrary -and $null -ne $list.PSObject.Methods['GetItems'] -and [string]$list.RootFolder.ServerRelativeUrl -notmatch '/_catalogs/') {
                            try {
                                # The workbooks only: the size of each is read from its file, so the query stays light.
                                $excelQuery = & $newPagedQuery -RowLimit 200 -QueryText '<Where><Eq><FieldRef Name="File_x0020_Type" /><Value Type="Text">xlsx</Value></Eq></Where>'
                                & $setQueryProperty $excelQuery 'ViewFields' '<FieldRef Name="FileRef" />'
                                & $setQueryProperty $excelQuery 'ViewFieldsOnly' $true
                                # The file type column is not indexed; an override lets farm administrators pass the list view threshold.
                                & $setQueryProperty $excelQuery 'QueryThrottleMode' 'Override'
                                $excelScanCount = 0
                                $hasUnscannedExcel = $false
                                $excelPosition = $null
                                do {
                                    & $setQueryProperty $excelQuery 'ListItemCollectionPosition' $excelPosition
                                    $excelBatch = $list.GetItems($excelQuery)
                                    foreach ($excelItem in (& $getBatchItems $excelBatch)) {
                                        if ($excelScanCount -ge $maxExcelFileScan) {
                                            $hasUnscannedExcel = $true
                                            break
                                        }
                                        $excelScanCount++
                                        if ($null -eq $excelItem.File) {
                                            throw "The file of a workbook is unavailable on '$listTitle'."
                                        }
                                        $excelSize = Get-SPSPropertyValue -InputObject $excelItem.File -Name 'Length'
                                        if ($null -eq $excelSize) {
                                            throw "The size of a workbook could not be read on '$listTitle'."
                                        }
                                        if ([double]$excelSize -ge $largeExcelFileBytes) {
                                            $signals.LargeExcelFileCount++
                                            if ($largeExcelFileExamples.Count -lt 5) {
                                                $excelIdentity = [string](& $getFileIdentity $excelItem.File $excelItem)
                                                $largeExcelFileExamples.Add(('{0} ({1} MB)' -f $excelIdentity, ([double]$excelSize / 1MB).ToString('0.#', [System.Globalization.CultureInfo]::InvariantCulture)))
                                            }
                                        }
                                    }
                                    $excelPosition = & $getBatchPosition $excelBatch
                                    if ($excelScanCount -ge $maxExcelFileScan -and $null -ne $excelPosition) {
                                        $hasUnscannedExcel = $true
                                    }
                                } while ($null -ne $excelPosition -and $excelScanCount -lt $maxExcelFileScan)

                                if ($hasUnscannedExcel) {
                                    [void]$lowerBoundSignal.Add('LargeExcelFileCount')
                                    Write-Warning -Message "Excel file scan stopped on '$listTitle' in web '$($web.Url)' after $maxExcelFileScan workbook(s). Increase LargeContentThresholds.MaxItemsForExcelFileScanPerLibrary to check more workbooks; the count is a lower bound."
                                }
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                Write-Warning -Message "Could not scan the Excel files on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                            }
                        }

                        # Audience targeting: the Target Audiences column says which audiences an item is shown to. That data does not
                        # migrate, so the item is shown to everybody afterwards. Hidden lists and the system catalogs are left out.
                        if (-not $skipAudienceTargeting -and -not $isHiddenList -and $null -ne $list.PSObject.Methods['GetItems'] -and [string]$list.RootFolder.ServerRelativeUrl -notmatch '/_catalogs/') {
                            # What the scan finds is counted even when a later read fails: the counts are then lower bounds, and the site collection is partial.
                            $audienceListUrl = [string]$list.RootFolder.ServerRelativeUrl
                            $targetedItemCount = 0
                            $listAudienceIds = [System.Collections.Generic.List[string]]::new()
                            $listDistributionLists = [System.Collections.Generic.List[string]]::new()
                            $listSharePointGroups = [System.Collections.Generic.List[string]]::new()
                            $listUnrecognized = [System.Collections.Generic.List[string]]::new()
                            try {
                                $audienceField = Get-SPSAudienceTargetingField -List $list
                                if ($null -ne $audienceField) {
                                    $audienceFieldName = [string](Get-SPSPropertyValue -InputObject $audienceField -Name 'InternalName')
                                    if ([string]::IsNullOrWhiteSpace($audienceFieldName)) {
                                        throw "The internal name of the audience targeting column of '$listTitle' could not be read."
                                    }
                                    # The column is not filtered on, because its behavior in a query is not documented: the pages are read
                                    # in order of ID and the value is tested here. The override lets farm administrators pass the threshold.
                                    $audienceQuery = & $newPagedQuery -RowLimit 200
                                    & $setQueryProperty $audienceQuery 'ViewFields' ('<FieldRef Name="{0}" />' -f $audienceFieldName)
                                    & $setQueryProperty $audienceQuery 'ViewFieldsOnly' $true
                                    & $setQueryProperty $audienceQuery 'QueryThrottleMode' 'Override'
                                    $audienceScanCount = 0
                                    $hasUnscannedAudienceItems = $false
                                    $audiencePosition = $null
                                    do {
                                        & $setQueryProperty $audienceQuery 'ListItemCollectionPosition' $audiencePosition
                                        $audienceBatch = $list.GetItems($audienceQuery)
                                        foreach ($audienceItem in (& $getBatchItems $audienceBatch)) {
                                            if ($audienceScanCount -ge $maxAudienceScan) {
                                                $hasUnscannedAudienceItems = $true
                                                break
                                            }
                                            $audienceScanCount++
                                            $audienceValue = [string]$audienceItem[$audienceFieldName]
                                            if ([string]::IsNullOrWhiteSpace($audienceValue)) {
                                                continue
                                            }
                                            $audienceTarget = ConvertFrom-SPSAudienceTarget -Value $audienceValue
                                            if ($audienceTarget.IsEmpty) {
                                                continue
                                            }
                                            $targetedItemCount++
                                            foreach ($audienceId in $audienceTarget.AudienceId) { if (-not $listAudienceIds.Contains($audienceId)) { $listAudienceIds.Add($audienceId) } }
                                            foreach ($distributionList in $audienceTarget.DistributionList) { if (-not $listDistributionLists.Contains($distributionList)) { $listDistributionLists.Add($distributionList) } }
                                            foreach ($sharePointGroup in $audienceTarget.SharePointGroup) { if (-not $listSharePointGroups.Contains($sharePointGroup)) { $listSharePointGroups.Add($sharePointGroup) } }
                                            foreach ($otherToken in $audienceTarget.Unrecognized) { if (-not $listUnrecognized.Contains($otherToken)) { $listUnrecognized.Add($otherToken) } }
                                        }
                                        $audiencePosition = & $getBatchPosition $audienceBatch
                                        if ($audienceScanCount -ge $maxAudienceScan -and $null -ne $audiencePosition) {
                                            $hasUnscannedAudienceItems = $true
                                        }
                                    } while ($null -ne $audiencePosition -and $audienceScanCount -lt $maxAudienceScan)

                                    if ($hasUnscannedAudienceItems) {
                                        [void]$lowerBoundSignal.Add('AudienceTargetedListCount')
                                        [void]$lowerBoundSignal.Add('AudienceTargetedItemCount')
                                        Write-Warning -Message "Audience targeting scan stopped on '$listTitle' in web '$($web.Url)' after $maxAudienceScan item(s). Increase LargeContentThresholds.MaxItemsForAudienceTargetingScanPerList to check more items; the counts are lower bounds."
                                    }
                                }
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                $lowerBound = if ($targetedItemCount -gt 0) { " The $targetedItemCount item(s) found before the failure are counted: the counts are lower bounds." } else { '' }
                                Write-Warning -Message "Could not scan the audience targeting on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)$lowerBound"
                            }
                            if ($targetedItemCount -gt 0) {
                                $signals.AudienceTargetedListCount++
                                $signals.AudienceTargetedItemCount += $targetedItemCount
                                if ($audienceTargetedLists.Count -lt 5) {
                                    $audienceTargetedLists.Add([PSCustomObject]@{
                                            ListUrl          = $audienceListUrl
                                            ItemCount        = $targetedItemCount
                                            AudienceId       = $listAudienceIds.ToArray()
                                            DistributionList = $listDistributionLists.ToArray()
                                            SharePointGroup  = $listSharePointGroups.ToArray()
                                            Unrecognized     = $listUnrecognized.ToArray()
                                        })
                                }
                            }
                        }

                        # Site notebook: the Site Notebook feature creates a OneNote notebook, a folder named after the site, in the Site
                        # Assets library. Its name changes with the migration, so the links to it break. A notebook is a folder that SharePoint
                        # marks with the HTML file type OneNote.Notebook; the folders are listed and the mark is tested here.
                        if (-not $skipSiteNotebook -and $isDocumentLibrary -and $null -ne $list.PSObject.Methods['GetItems'] -and [string]$list.RootFolder.ServerRelativeUrl -match '(?i)/SiteAssets$') {
                            try {
                                $notebookQuery = & $newPagedQuery -RowLimit 200 -QueryText '<Where><Eq><FieldRef Name="FSObjType" /><Value Type="Integer">1</Value></Eq></Where>'
                                & $setQueryProperty $notebookQuery 'QueryThrottleMode' 'Override'
                                $notebookScanCount = 0
                                $hasUnscannedNotebookFolders = $false
                                $notebookPosition = $null
                                do {
                                    & $setQueryProperty $notebookQuery 'ListItemCollectionPosition' $notebookPosition
                                    $notebookBatch = $list.GetItems($notebookQuery)
                                    foreach ($notebookItem in (& $getBatchItems $notebookBatch)) {
                                        if ($notebookScanCount -ge $maxNotebookScan) {
                                            $hasUnscannedNotebookFolders = $true
                                            break
                                        }
                                        $notebookScanCount++
                                        if ([string]$notebookItem['HTML_x0020_File_x0020_Type'] -ne 'OneNote.Notebook') {
                                            continue
                                        }
                                        $notebookName = [string]$notebookItem['FileLeafRef']
                                        if ([string]::IsNullOrWhiteSpace($notebookName)) {
                                            throw "The name of a notebook could not be read on '$listTitle'."
                                        }
                                        if (-not $notebookName.EndsWith('Notebook', [System.StringComparison]::OrdinalIgnoreCase)) {
                                            continue
                                        }
                                        $signals.SiteNotebookCount++
                                        if ($siteNotebookExamples.Count -lt 5) {
                                            $notebookPath = [string]$notebookItem['FileRef']
                                            if ([string]::IsNullOrWhiteSpace($notebookPath)) {
                                                $notebookPath = '{0}/{1}' -f [string]$list.RootFolder.ServerRelativeUrl, $notebookName
                                            }
                                            $siteNotebookExamples.Add($notebookPath)
                                        }
                                    }
                                    $notebookPosition = & $getBatchPosition $notebookBatch
                                    if ($notebookScanCount -ge $maxNotebookScan -and $null -ne $notebookPosition) {
                                        $hasUnscannedNotebookFolders = $true
                                    }
                                } while ($null -ne $notebookPosition -and $notebookScanCount -lt $maxNotebookScan)

                                if ($hasUnscannedNotebookFolders) {
                                    [void]$lowerBoundSignal.Add('SiteNotebookCount')
                                    Write-Warning -Message "Site notebook scan stopped on '$listTitle' in web '$($web.Url)' after $maxNotebookScan folder(s). Increase LargeContentThresholds.MaxItemsForNotebookScanPerLibrary to check more folders; the count is a lower bound."
                                }
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                Write-Warning -Message "Could not scan the site notebooks on '$listTitle' in web '$($web.Url)': $($_.Exception.Message)"
                            }
                        }
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    $signals.ContentTypeInventoryComplete = $false
                    Write-Warning -Message "Lists could not be fully enumerated on web '$($web.Url)': $($_.Exception.Message)"
                }

                # The web parts of the pages are read once the lists are, so that a page found in two places is read once.
                foreach ($webPartPageUrl in @($webPartPages.Keys)) {
                    try {
                        foreach ($scriptWebPartKind in @(Get-SPSPageScriptWebPart -File $webPartPages[$webPartPageUrl])) {
                            $signals.ScriptWebPartCount++
                            if ($scriptWebPartExamples.Count -lt 5) {
                                $scriptWebPartExamples.Add(('{0} ({1})' -f $webPartPageUrl, $scriptWebPartKind))
                            }
                        }
                    }
                    catch {
                        $signals.CustomizationInventoryComplete = $false
                        $unreadablePageCount++
                        # A systematic failure would otherwise warn once per page, and a library can hold hundreds.
                        if ($unreadablePageCount -le $maxPageWarnings) {
                            Write-Warning -Message "Could not read the web parts of page '$webPartPageUrl' in web '$($web.Url)': $($_.Exception.Message)"
                        }
                    }
                }

                # SPWeb.Alerts covers every user. The count stays exact; rows stop at the per-site cap.
                try {
                    $webAlerts = $web.Alerts
                    if ($null -eq $webAlerts) {
                        throw 'The alert collection is unavailable.'
                    }
                    $webAlertCount = Get-SPSPropertyValue -InputObject $webAlerts -Name 'Count'
                    if ($null -eq $webAlertCount) {
                        throw 'The alert count could not be read.'
                    }
                    $signals.SharePointAlertCount += [int]$webAlertCount

                    if ([int]$webAlertCount -gt 0) {
                        foreach ($webAlert in $webAlerts) {
                            if ($sharePointAlerts.Count -ge $maxAlertRows) {
                                $alertRowsLeftOut = $true
                                break
                            }
                            try {
                                $sharePointAlerts.Add((ConvertTo-SPSSharePointAlertRecord -Alert $webAlert -SiteUrl $Site.Url -WebUrl $web.Url -IncludeUserLogin $includeAlertUserLogin -UserLoginCache $alertUserLogins))
                            }
                            catch {
                                $signals.CustomizationInventoryComplete = $false
                                $unreadableAlertCount++
                                # A systematic failure would otherwise warn once per alert, and a site can hold thousands.
                                if ($unreadableAlertCount -le $maxAlertWarnings) {
                                    Write-Warning -Message "Could not read an alert on web '$($web.Url)': $($_.Exception.Message)"
                                }
                            }
                        }
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read the alerts on web '$($web.Url)': $($_.Exception.Message)"
                }

                # SharePoint 2013 platform: Workflow Manager subscriptions. A Workflow Manager that is not connected,
                # or that cannot be read, gives no count: the signals are not collected, so that a 0 always means that
                # none was found. Only a Workflow Manager that is not connected (IsConnected is false) is a setting of
                # the farm: one that cannot be checked or read raises, and is a warning and a partial assessment. The
                # connection is a setting of the web application, so once a web cannot be read the other webs of the
                # site collection are not asked.
                if (-not $workflowManagerUnread) {
                    try {
                        $workflowSubscriptionCount = Get-SPSWorkflowSubscriptionCount -Web $web
                        if ($null -eq $workflowSubscriptionCount) {
                            $workflowManagerUnread = $true
                            $workflowManagerNotConnected = $true
                        }
                        else {
                            $signals.Workflow2013Count += [int]$workflowSubscriptionCount
                            $workflowRunningCount = Get-SPSWorkflowRunningInstanceCount -Web $web
                            if ($null -eq $workflowRunningCount) {
                                $workflowRunningUnread = $true
                            }
                            else {
                                $signals.Workflow2013RunningInstanceCount += [int]$workflowRunningCount
                            }
                        }
                    }
                    catch {
                        $workflowManagerUnread = $true
                        $signals.CustomizationInventoryComplete = $false
                        Write-Warning -Message "Workflow Manager subscriptions or running instances could not be read on web '$($web.Url)', so Workflow2013Count and Workflow2013RunningInstanceCount are not collected for site collection '$($Site.Url)': $($_.Exception.Message)"
                    }
                }

                if ($web.HasUniqueRoleAssignments) {
                    $signals.UniquePermissionsCount += @($web.RoleAssignments).Count
                }

                if (Test-SPSCustomMasterPage -Url ([string]$web.CustomMasterUrl)) {
                    $signals.CustomMasterPage = $true
                }

                try {
                    # A getter that fails raises: an unreadable setting must not look like a web without alternate CSS.
                    $alternateCssUrl = ([string](Get-SPSPropertyValue -InputObject $web -Name 'AlternateCssUrl')).Trim()
                    if ($alternateCssUrl) {
                        $signals.AlternateCssUrlCount++
                        if ($alternateCssExamples.Count -lt 5) {
                            $alternateCssExamples.Add(('{0} ({1})' -f $web.Url, $alternateCssUrl))
                        }
                    }
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not read the alternate CSS URL on web '$($web.Url)': $($_.Exception.Message)"
                }

                if ($customFeatureSet.Count -gt 0 -or $fullTrustFeatureSet.Count -gt 0) {
                    foreach ($feature in $web.Features) {
                        $featureId = $feature.DefinitionId.ToString()
                        $isCustomFeature = $customFeatureSet.Contains($featureId)
                        $isFullTrustFeature = $fullTrustFeatureSet.Contains($featureId)
                        if ($isCustomFeature) {
                            $signals.UsesCustomFarmFeature = $true
                        }
                        if ($isFullTrustFeature) {
                            $signals.UsesFullTrustCode = $true
                        }
                        if ($isCustomFeature -or $isFullTrustFeature) {
                            Add-SPSCustomFeatureActivation -Table $customFeatureTable -FeatureId $featureId.ToLowerInvariant() -Scope 'Web' -WebUrl ([System.String]$web.Url) -IsFullTrust $isFullTrustFeature
                        }
                    }
                }
            }
            catch {
                $signals.CustomizationInventoryComplete = $false
                $signals.ContentTypeInventoryComplete = $false
                Write-Warning -Message "Signal collection issue on web '$($web.Url)': $($_.Exception.Message)"
            }
            finally {
                try {
                    $web.Dispose()
                }
                catch {
                    $signals.CustomizationInventoryComplete = $false
                    Write-Warning -Message "Could not dispose web '$($web.Url)': $($_.Exception.Message)"
                }
            }
        }
    }
    catch {
        $signals.CustomizationInventoryComplete = $false
        $signals.ContentTypeInventoryComplete = $false
        Write-Warning -Message "Webs could not be fully enumerated for '$($Site.Url)': $($_.Exception.Message)"
    }

    if ($alertRowsLeftOut) {
        $signals.CustomizationInventoryComplete = $false
        Write-Warning -Message "Alert rows stopped after $maxAlertRows on site '$($Site.Url)'; SharePointAlertCount stays exact. Increase LargeContentThresholds.MaxAlertRowsPerSite to export more."
    }
    if ($unreadableAlertCount -gt $maxAlertWarnings) {
        Write-Warning -Message "$($unreadableAlertCount - $maxAlertWarnings) more alert(s) could not be read on site '$($Site.Url)'; only the first $maxAlertWarnings are reported."
    }
    if ($unreadablePageCount -gt $maxPageWarnings) {
        Write-Warning -Message "$($unreadablePageCount - $maxPageWarnings) more page(s) could not be read on site '$($Site.Url)'; only the first $maxPageWarnings are reported."
    }

    # The custom farm features that the site collection and its webs activate: the rows, how many features there are, the
    # solutions behind them and the first ones. A failure leaves the other signals as they are, and the site collection incomplete.
    try {
        $customFeatureRows = @(ConvertTo-SPSCustomFeatureRow -Table $customFeatureTable -SiteUrl ([System.String]$Site.Url) -Catalog $CustomFeatureCatalog)
        $signals.CustomFarmFeatures = $customFeatureRows
        $signals.CustomFarmFeatureCount = @($customFeatureRows | ForEach-Object { $_.FeatureId } | Sort-Object -Unique).Count
        $signals.CustomFarmFeatureSolutions = (@($customFeatureRows | ForEach-Object { $_.SolutionName } | Where-Object { $_ } | Sort-Object -Unique) -join '; ')
        $signals.CustomFarmFeatureExamples = Get-SPSCustomFeatureExample -Row $customFeatureRows
    }
    catch {
        $signals.CustomizationInventoryComplete = $false
        Write-Warning -Message "Could not list the custom farm features of site collection '$($Site.Url)': $($_.Exception.Message)"
    }

    # The totals by assembly come from the count and not from the detail, so that the cap of the detail and a detail that fails never change them.
    $signals.EventReceiverAssemblyTotals = @(
        foreach ($assemblyTotal in $receiverAssemblyTotal.Values) {
            $identity = ConvertFrom-SPSAssemblyName -DisplayName $assemblyTotal.Assembly
            [PSCustomObject]@{
                SiteUrl        = [System.String]$Site.Url
                AssemblyName   = $identity.Name
                PublicKeyToken = $identity.PublicKeyToken
                ReceiverCount  = [System.Int32]$assemblyTotal.ReceiverCount
                Ignored        = [System.Boolean]$assemblyTotal.Ignored
            }
        }
    )

    # The detail never changes the signal: when it cannot be built, the site keeps its counts and has no rows for it.
    if (-not $eventReceiverDetailError) {
        try {
            $eventReceiverClasses = @(ConvertTo-SPSEventReceiverClassRow -Table $eventReceiverTable -SiteUrl ([System.String]$Site.Url) -SolutionAssemblyIndex $SolutionAssemblyIndex)
            $eventReceiverExamples = Get-SPSEventReceiverExample -Row $eventReceiverClasses
            $signals.EventReceiverClasses = $eventReceiverClasses
            $signals.EventReceiverExamples = $eventReceiverExamples
        }
        catch {
            $eventReceiverDetailError = $_.Exception.Message
        }
    }
    if ($eventReceiverDetailError) {
        Write-Warning -Message "The event receivers of site '$($Site.Url)' could not be listed by assembly and class: $eventReceiverDetailError; EventReceivers stays exact."
    }
    elseif ($eventReceiverGroupsLeftOut) {
        Write-Warning -Message "Event receiver rows stopped after $maxEventReceiverGroup assemblies and classes on site '$($Site.Url)'; EventReceivers stays exact."
    }

    # The detail never changes the signals: when it cannot be built, the site keeps its counts and has no rows for it.
    try {
        $workflowRows = @(
            @($workflowTable.Current) + @($workflowTable.Previous) |
                Sort-Object -Property @{ Expression = { $_.WebUrl } }, @{ Expression = { $_.Scope -ne 'Web' } }, @{ Expression = { $_.ListTitle } }, @{ Expression = { $_.WorkflowName } }
        )
        $workflowExamples = Get-SPSWorkflowAssociationExample -Row $workflowRows
        $signals.WorkflowAssociations = $workflowRows
        $signals.Workflow2010Examples = $workflowExamples
    }
    catch {
        if (-not $workflowRowError) {
            $workflowRowError = $_.Exception.Message
        }
    }
    if ($workflowRowError) {
        Write-Warning -Message "The workflow associations of site '$($Site.Url)' could not be fully listed: $workflowRowError; Workflow2010Count and Workflow2010RunningInstanceCount stay exact."
    }
    if ($workflowRowsLeftOut) {
        Write-Warning -Message "Workflow association rows of previous versions stopped after $maxWorkflowPreviousVersion on site '$($Site.Url)'; Workflow2010Count and Workflow2010RunningInstanceCount stay exact."
    }

    $signals.SubsiteCount = $subsites.Count
    if ($subsites.Count -gt 0) {
        $signals.MaxSubsiteDepth = [System.Int32](($subsites | Measure-Object -Property Depth -Maximum).Maximum)
    }
    $signals.SubsiteExamples = @(
        $subsites |
            Sort-Object -Property @{ Expression = { $_.Depth }; Descending = $true }, @{ Expression = { $_.RelativeUrl } } |
            Select-Object -First 5 |
            ForEach-Object { '{0} (level {1})' -f $_.RelativeUrl, $_.Depth }
    ) -join '; '
    $signals.ContentTypeCount = $contentTypeIds.Count
    $signals.ContentTypes = $contentTypes.ToArray()
    $signals.LargeListExamples = $largeListExamples -join '; '
    $signals.LargeListViewExamples = $largeListViewExamples -join '; '
    $signals.CheckedOutFileExamples = $checkedOutFileExamples -join '; '
    $signals.FileVersionExamples = $fileVersionExamples -join '; '
    $signals.LargeExcelFileExamples = $largeExcelFileExamples -join '; '
    $signals.SiteNotebookExamples = $siteNotebookExamples -join '; '
    $signals.CustomizedProfilePageExamples = $customizedProfilePageExamples -join '; '
    if ($audienceTargetedLists.Count -gt 0) {
        # The names are read once for the lists that are shown; an audience that has none is shown by its ID.
        $audienceNames = Resolve-SPSAudienceName -Site $Site -AudienceId @($audienceTargetedLists | ForEach-Object { $_.AudienceId } | Select-Object -Unique)
        $audienceExamples = [System.Collections.Generic.List[string]]::new()
        foreach ($targetedList in $audienceTargetedLists) {
            $targetLabels = [System.Collections.Generic.List[string]]::new()
            foreach ($audienceId in $targetedList.AudienceId) {
                $targetLabels.Add($(if ($audienceNames.ContainsKey($audienceId)) { [string]$audienceNames[$audienceId] } else { $audienceId }))
            }
            foreach ($distributionList in $targetedList.DistributionList) {
                # A distribution list is a distinguished name; its common name is what a reader knows it by.
                $targetLabels.Add($(if ($distributionList -match '(?i)^cn=((?:\\.|[^,\\])+)') { $Matches[1] } else { $distributionList }))
            }
            foreach ($sharePointGroup in $targetedList.SharePointGroup) { $targetLabels.Add($sharePointGroup) }
            foreach ($otherToken in $targetedList.Unrecognized) { $targetLabels.Add($otherToken) }
            $shownLabels = $targetLabels.ToArray() | Select-Object -First 5
            $labelText = $shownLabels -join ', '
            if ($targetLabels.Count -gt 5) {
                $labelText += ' (+{0} more)' -f ($targetLabels.Count - 5)
            }
            $audienceExamples.Add(('{0} ({1} item(s): {2})' -f $targetedList.ListUrl, $targetedList.ItemCount, $labelText))
        }
        $signals.AudienceTargetedExamples = $audienceExamples -join '; '
    }
    $signals.AppInstanceExamples = $appInstanceExamples -join '; '
    $signals.CustomizedPageExamples = $customizedPageExamples -join '; '
    $signals.CustomPermissionLevelCount = $customPermissionLevels.Count
    $signals.CustomPermissionLevelExamples = $customPermissionLevelExamples -join '; '
    $signals.EmailEnabledListExamples = $emailEnabledListExamples -join '; '
    $signals.HtmlFileExamples = $htmlFileExamples -join '; '
    $signals.ManagedMetadataListCount = $managedMetadataLists.Count
    $signals.ManagedMetadataTermSetCount = $managedMetadataTermSets.Count
    $signals.ManagedMetadataExamples = $managedMetadataExamples -join '; '
    $signals.ManagedMetadataLists = $managedMetadataLists.ToArray()
    $signals.ExternalListCount = $externalListCount
    $signals.ExternalListExamples = $externalListExamples -join '; '
    $signals.ExternalLists = $externalLists.ToArray()
    $signals.SharePointAlerts = $sharePointAlerts.ToArray()
    $signals.AlternateCssUrlExamples = $alternateCssExamples -join '; '
    $signals.XsltListViewExamples = $xsltListViewExamples -join '; '
    $signals.ScriptWebPartExamples = $scriptWebPartExamples -join '; '
    $signals.ClassicExperienceOptOutExamples = $classicOptOutExamples -join '; '
    $signals.ClassicExperienceListExamples = $classicExperienceListExamples -join '; '
    $signals.PublishingPageLayoutCount = $publishingLayouts.Count
    $signals.PublishingPageLayoutExamples = @(
        $publishingLayouts.Values |
            Sort-Object -Property @{ Expression = { $_.PageCount }; Descending = $true }, @{ Expression = { $_.Name } } |
            Select-Object -First 5 |
            ForEach-Object { '{0} ({1})' -f $_.Name, $_.PageCount }
    ) -join '; '
    # The names come in a fixed order, so that two runs of the same farm give the same text.
    $signals.LowerBoundSignals = @(
        'CheckedOutFileCount', 'FileVersionCount', 'PublishingPageLayoutCount', 'ScriptWebPartCount', 'HtmlFileCount', 'LargeExcelFileCount',
        'AudienceTargetedListCount', 'AudienceTargetedItemCount', 'SiteNotebookCount' |
            Where-Object { $lowerBoundSignal.Contains($_) }
    ) -join '; '
    # A collector that was skipped did not look: its signals are empty and named, they are not at 0.
    if ($notCollectedName.Count -gt 0) {
        $collectorOption = Get-SPSCollectorOption -Settings @{ Exclude = $ExcludedCollector }
        Add-SPSNotCollectedSignal -Signals $signals -Name $collectorOption.NotCollected -Column $collectorOption.Column
    }
    # A Workflow Manager that was not connected, or that could not be read, did not look either: a 0 would say that none was found.
    # WorkflowManagerNotConnected is not a column: the assessment reads it to tell, once for each web application, that Workflow
    # Manager is not connected, which a read that failed on one site collection (a warning of its own) does not say.
    $signals.WorkflowManagerNotConnected = $workflowManagerNotConnected
    if ($workflowManagerUnread) {
        Add-SPSNotCollectedSignal -Signals $signals -Name @(Get-SPSWorkflowManagerSignalName)
    }
    elseif ($workflowRunningUnread) {
        Add-SPSNotCollectedSignal -Signals $signals -Name 'Workflow2013RunningInstanceCount'
    }
    $modernBlockers = Get-SPSModernBlocker -Signals $signals
    $signals.ModernBlockerCount = $modernBlockers.Count
    $signals.ModernBlockers = $modernBlockers.Summary
    return $signals
}

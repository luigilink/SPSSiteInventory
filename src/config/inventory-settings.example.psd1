# =====================================================================================
# SPSSiteInventory - Inventory settings (example)
#
# Copy this file to inventory-settings.psd1 and adjust the values for your farm. The
# real inventory-settings.psd1 is gitignored so environment-specific details (URLs,
# in-house solution names) stay out of version control.
#
# No client-specific value ships in this repository: this file is a neutral example.
# =====================================================================================
@{
    # Free-form environment identifier, used in output file names and the banner.
    EnvName = 'PROD'

    # Optional list of web application URLs to scan. Leave empty to scan every content
    # web application in the farm.
    WebApplicationUrl = @()

    # Custom farm solutions (WSP) are auto-detected by default: a solution is treated as
    # custom unless its name looks like a Microsoft / out-of-the-box solution. You usually
    # do NOT need to configure anything here.
    #
    # CustomSolutionPrefix is an optional OVERRIDE: list case-insensitive name prefixes to
    # force a solution to be treated as custom when auto-detection wrongly classifies it as
    # Microsoft. Leave empty to rely on auto-detection alone.
    CustomSolutionPrefix = @()

    # Optional: turn auto-detection off to fall back to the legacy behaviour where only
    # CustomSolutionPrefix decides which solutions are custom.
    # AutoDetectCustomSolutions = $true

    # Optional: extra name prefixes to treat as Microsoft / out-of-the-box during
    # auto-detection (for example a known vendor package that should not count as custom).
    # KnownMicrosoftSolutionPrefix = @()

    # Folder where the reports (CSV, JSON and HTML) are written. Leave it empty to write them in a
    # Reports folder next to Invoke-SPSSiteInventory.ps1, as the logs go to a Logs folder next to it.
    OutputFolder = ''

    # Days of run logs kept under the Logs folder.
    LogRetentionDays = 90

    # -------------------------------------------------------------------------------
    # Large-content risk thresholds
    #
    # These thresholds drive large-content signals collected per site:
    # - IsLargeSite (site size >= LargeSiteSizeGB)
    # - LargeListCount / LargeListViewCount
    # - CheckedOutFileCount
    # - FileVersionCount
    #
    # File-version counting scans document-library items. To keep runtime predictable,
    # MaxItemsForVersionScanPerLibrary caps per-library scanning; when hit, a warning is
    # emitted and the count is a lower bound (the signal is named in the LowerBoundSignals
    # column), but the site stays complete: it is not marked partial and keeps its category
    # and wave. MaxItemsForPublishingPageScanPerLibrary applies the same cap to the
    # page-layout scan of publishing Pages libraries, and MaxItemsForHtmlFileScanPerLibrary
    # to the .htm/.html file count (collected only in web applications that use Permissive
    # browser file handling), and MaxItemsForCheckedOutFileScanPerLibrary to the checked-out
    # files that CheckedOutFileCount reads in each document library, so that the time spent on
    # a library that has a lot of them is bounded. A scan that cannot read still marks the site partial.
    #
    # ScriptWebPartCount reads the web parts of the home page of each web and of the pages of
    # its Site Pages and Pages libraries: MaxItemsForWebPartScanPerLibrary caps how many pages
    # of each library are read, and a library above it leaves the count a lower bound.
    #
    # LargeExcelFileCount counts the Excel workbooks (.xlsx) of at least LargeExcelFileSizeMB (10 MB:
    # the size above which SharePoint Online asks the user to open a workbook in Excel instead of the
    # browser); MaxItemsForExcelFileScanPerLibrary caps how many workbooks are checked in a library.
    #
    # AudienceTargetedItemCount counts the list items that target an audience (the Target Audiences
    # column); MaxItemsForAudienceTargetingScanPerList caps how many items are read in each list that
    # has the column, and a list above it leaves the counts lower bounds. SiteNotebookCount counts the
    # site notebooks of the Site Assets library; MaxItemsForNotebookScanPerLibrary caps how many
    # folders of that library are read.
    #
    # MaxAlertRowsPerSite caps how many SharePoint alert rows are exported per site
    # collection; SharePointAlertCount stays exact. When the cap is hit, the site is
    # marked partial and a warning is emitted.
    # -------------------------------------------------------------------------------
    LargeContentThresholds = @{
        LargeSiteSizeGB = 100
        LargeListItemCount = 5000
        LargeListViewRowLimit = 5000
        CheckedOutFileCount = 1
        MaxItemsForCheckedOutFileScanPerLibrary = 2000
        FileVersionCount = 50
        MaxItemsForVersionScanPerLibrary = 2000
        MaxItemsForPublishingPageScanPerLibrary = 2000
        MaxItemsForHtmlFileScanPerLibrary = 2000
        MaxItemsForWebPartScanPerLibrary = 200
        LargeExcelFileSizeMB = 10
        MaxItemsForExcelFileScanPerLibrary = 2000
        MaxItemsForAudienceTargetingScanPerList = 2000
        MaxItemsForNotebookScanPerLibrary = 2000
        MaxAlertRowsPerSite = 5000
    }

    # -------------------------------------------------------------------------------
    # Collectors (optional)
    #
    # On a very large farm (tens of terabytes) a scan can take too long, and some collectors are
    # slow: FileVersionCount reads the versions of every file, CheckedOutFileCount pages through
    # every library. Collectors.Exclude lists the signals whose collection is skipped. The names
    # are validated: FileVersionCount, CheckedOutFileCount, HtmlFileCount, LargeExcelFileCount,
    # SiteNotebookCount and AudienceTargetedListCount / AudienceTargetedItemCount (one scan gives
    # both counts) can be skipped; any other name is rejected, and so are Workflow2010Count and
    # InfoPathFormCount, which are mandatory (they are cheap and they are the core of the assessment).
    #
    # A skipped signal is NOT collected, which is not the same as 0: its columns are empty in the
    # CSV and JSON files, NotCollectedSignals names it, the HTML report says "Not collected", and
    # the reasons of the score say that it is not counted. A skipped signal that has a weight in
    # Scoring.Weights, or is in Scoring.BlockingSignals, raises a warning in the log, because it
    # then adds nothing to the score and cannot block. Leave the section out (the default) to
    # collect every signal, as in the earlier versions.
    # -------------------------------------------------------------------------------
    # Collectors = @{
    #     Exclude = @('FileVersionCount', 'CheckedOutFileCount')
    # }

    # -------------------------------------------------------------------------------
    # LightScan (optional)
    #
    # On a very large farm a few site collections hold most of the content, and the collectors that read
    # the files of every library take most of the time there. Collectors.Exclude skips a collector for
    # every site collection; LightScan skips some of them only for the site collections that reach
    # AboveSizeGB (the size that the inventory gives, in GB), and reads the others in full. The names are
    # those of Collectors.Exclude and are validated. AboveSizeGB is a number greater than 0, Exclude names
    # at least one collector, and a section that has a setting must have both.
    #
    # A light site collection does not collect the signals of those collectors: they are NOT collected,
    # which is not the same as 0 (NotCollectedSignals names them and the HTML report says "Not collected"),
    # ScanProfile says Light for it, and its assessment is not partial. The log says before the scan how
    # many site collections reach the size, so that the threshold can be moved, and warns for a skipped
    # signal that has a weight in Scoring.Weights or is in Scoring.BlockingSignals. A site collection whose
    # size is not known is read in full. Leave the section out (the default) to read every site collection
    # in full, as in the earlier versions.
    # -------------------------------------------------------------------------------
    # LightScan = @{
    #     AboveSizeGB = 500
    #     Exclude = @('FileVersionCount', 'CheckedOutFileCount', 'LargeExcelFileCount')
    # }

    # -------------------------------------------------------------------------------
    # EventReceivers (optional)
    #
    # The EventReceivers signal counts the event receivers that are registered from a custom
    # assembly. An antivirus or a backup agent registers its receivers on the lists of every site
    # collection, so one assembly can make almost all the receivers of a farm, and most of the
    # score of the signal. EventReceivers.IgnoreAssemblies lists the assemblies whose receivers are
    # left out of the signal and of the score. Each name is a pattern, matched without regard to
    # case against the assembly name (without its version and key) and against its full name; * and
    # ? are wildcards, so 'TrendMicro.PortalProtect.*' names every assembly of a product. A name
    # that is empty, made only of wildcards or not a valid pattern is rejected.
    #
    # An ignored receiver is not lost: IgnoredEventReceivers counts it for each site collection, and
    # the event receivers report lists it with Ignored set to True. When one assembly makes more than
    # half of the receivers of the farm, the log warns and gives the line to add here. Leave the
    # section out (the default) to count every custom receiver, as in the earlier versions.
    # -------------------------------------------------------------------------------
    # EventReceivers = @{
    #     IgnoreAssemblies = @('TrendMicro.PortalProtect.*')
    # }

    # -------------------------------------------------------------------------------
    # WebReport (optional)
    #
    # The inventory has one row for each site collection, and a subsite only shows as a count and a
    # few examples. A migration that gives every subsite a site of its own needs one row for each
    # web. WebReport.Enabled = $true turns on the web report: after the assessment, the scan reads the
    # webs of every site collection a second time, and writes the *-webs-* CSV and JSON files, with one
    # row for each web (the root web included): its URL, its title, its depth and its parent, its
    # template and language, whether it has unique permissions, the date of its last item, its lists
    # and libraries, and the custom farm features that it activates. The report is not in the HTML
    # report, and the size of a web is not read. The log gives the time that each site collection
    # took, and the slowest webs.
    #
    # The value must be $true or $false, and a setting other than Enabled is rejected, so that a
    # misspelled setting does not leave the report off. Leave the section out (the default) to read
    # the webs once, as in the earlier versions.
    # -------------------------------------------------------------------------------
    # WebReport = @{
    #     Enabled = $true
    # }

    # -------------------------------------------------------------------------------
    # Site-template parity rules (SMAT P0 scope)
    #
    # SPSSiteInventory maps each root-web template to:
    # - Compatible: known template families with supported SPO migration paths
    # - Unsupported: templates explicitly listed below
    # - Review: template values outside the supported map (manual validation needed)
    #
    # Language parity is best-effort:
    # - if SupportedLanguageLcid is empty, any recognized .NET culture is accepted;
    # - if populated, LCIDs outside the list are flagged for review.
    # -------------------------------------------------------------------------------
    TemplateParity = @{
        UnsupportedTemplates = @(
            'APP#0'
            'SPSMSITEHOST#0'
        )
        SupportedTemplatePrefixes = @(
            'STS#'
            'COMMUNITY#'
            'PROJECTSITE#'
            'SITEPAGEPUBLISHING#'
            'CMSPUBLISHING#'
            'BLANKINTERNET#'
            'SRCHCEN#'
            'WIKI#'
            'ENTERWIKI#'
            'BDR#'
            'OFFILE#'
            'GROUP#'
            'SPSPERS#'
            'SPSNEWS#'
            'SPSNHOME#'
        )
        # Optional: templates to force as "Review" even when they match a supported prefix.
        # BLOG templates are kept as review by default because migration usually
        # requires remapping to modern SPO structures.
        ReviewTemplatePrefixes = @('BLOG#')
        # Optional: allowed language LCIDs. Leave empty to accept any recognized culture.
        SupportedLanguageLcid = @()
    }

    # -------------------------------------------------------------------------------
    # Permission levels
    #
    # SharePoint gives Limited Access, Read, Contribute, Design, Full Control and Edit a
    # base type, so they are never reported as custom. The levels it provisions for
    # features and site templates (View Only, Approve, Manage Hierarchy, Restricted Read,
    # Restricted Interfaces for Translation, Moderate, Records Center Web Service
    # Submitters) are recognized by their English names. On a non-English farm, list the
    # localized names here; they are added to the English ones. Otherwise those levels
    # are reported as custom permission levels.
    # -------------------------------------------------------------------------------
    PermissionLevels = @{
        BuiltInNames = @()
    }

    # -------------------------------------------------------------------------------
    # Scope
    #
    # Personal sites (My Sites, template SPSPERS) belong to the OneDrive migration, and site
    # masters are the hidden site collections that SharePoint creates itself to speed up the
    # creation of personal sites (host name sitemaster- followed by a GUID). Neither is a
    # site to migrate, so both are left out of the inventory by default, also when this
    # section is missing. The My Site host (SPSMSITEHOST) is a real site and always stays.
    # Set an option to $true to keep that kind of site collection; set both to $true to
    # scan what version 1.x scanned. The values must be $true or $false. The report and the
    # log say how many site collections were left out.
    # -------------------------------------------------------------------------------
    Scope = @{
        IncludePersonalSites = $false
        IncludeSiteMasters = $false
    }

    # -------------------------------------------------------------------------------
    # HTML report
    #
    # The HTML report is one file until it has more site collections than HtmlSplitThreshold
    # (3000: about 5 MB, which still filters at once). A larger farm gets an entry page, with
    # the summary, the risk indicators, the alerts, the wave plan and the detail sections,
    # and the table of the site collections on pages of at most HtmlRowsPerPage of them
    # (500, about 1 MB a page), one series per category, in the same folder. The pages link
    # to each other with relative links: keep them together, and the folder can be moved,
    # zipped and sent. 0 never splits. The values must be whole numbers: HtmlSplitThreshold
    # from 0 to 10000000 and HtmlRowsPerPage from 50 to 5000.
    # -------------------------------------------------------------------------------
    Report = @{
        HtmlSplitThreshold = 3000
        HtmlRowsPerPage = 500
    }

    # -------------------------------------------------------------------------------
    # SharePoint alerts
    #
    # The SharePoint alerts report lists the "Alert Me" subscriptions of the users, with
    # the login name of each owner so that you can tell them which notifications to replace.
    # A login name is personal data: set IncludeUserLogin to $false to leave it out.
    # UserLoginName then stays empty and the owners are not looked up. The value must be
    # $true or $false.
    # -------------------------------------------------------------------------------
    SharePointAlerts = @{
        IncludeUserLogin = $true
    }

    # -------------------------------------------------------------------------------
    # Scoring engine (consumed by Measure-SPSSiteComplexity)
    #
    # Category mapping:
    #   1 Simple    - score below Moderate, no blocking signal
    #   2 Moderate  - score at or above Moderate
    #   3 Complex   - score at or above Complex
    #   4 Blocking  - any BlockingSignals value is truthy (overrides the score)
    # -------------------------------------------------------------------------------
    Scoring = @{
        # Weighted signals: weight * signal value is summed into the score.
        # Booleans count as 1 when true; counts contribute their value.
        Weights = @{
            # SharePoint 2010 workflows run on the legacy engine, retired in SharePoint
            # Online: they always need a rebuild, so they weigh heavily. Add
            # 'Workflow2010Count' to BlockingSignals below if your organization treats
            # any legacy workflow as a hard blocker.
            Workflow2010Count        = 3.0
            # SharePoint 2013 workflows (Workflow Manager) are a lighter, more direct
            # remediation, so they weigh less than their 2010 counterparts.
            Workflow2013Count        = 1.5
            # Running workflow instances indicate immediate cutover risk and cleanup
            # effort in addition to workflow definition migration.
            Workflow2010RunningInstanceCount = 1.0
            Workflow2013RunningInstanceCount = 0.5
            # SharePoint add-ins and app webs often require replacement planning in
            # SharePoint Online, especially for provider-hosted/custom add-ins.
            AppInstanceCount = 1.0
            AppWebCount = 1.5
            # Classic publishing sites rely on page layouts and publishing features that
            # need extensive remediation. Weighted, not blocking: add
            # 'PublishingInfrastructureEnabled' to BlockingSignals to treat them as projects.
            PublishingInfrastructureEnabled = 2.0
            PublishingWebCount = 0.5
            PublishingPageLayoutCount = 0.5
            PublishingPageCount = 0.001
            # Customized (unghosted) pages are reverted to their default state on migration.
            CustomizedPageCount = 1.0
            # Custom permission levels may not be carried over by migration tools and must
            # be recreated or replaced. Not blocking; see PermissionLevels above.
            CustomPermissionLevelCount = 0.5
            # Incoming e-mail is not available in SharePoint Online.
            EmailEnabledListCount = 0.5
            # .htm/.html files prompt a download under the Strict browser file handling that
            # SharePoint Online enforces. Counted only where a web application is Permissive.
            HtmlFileCount = 0.1
            # Managed metadata columns read their values from the term store, which is
            # migrated separately from the sites. Weighted, not blocking.
            ManagedMetadataListCount = 0.1
            ManagedMetadataTermSetCount = 0.25
            # External lists are backed by BCS external content types. BCS is retired in
            # SharePoint Online, so these lists cannot be migrated there and need a replacement
            # such as Power Apps. Weighted, and listed in BlockingSignals below.
            ExternalListCount = 1.0
            # Unsupported site templates cannot be migrated directly to SPO.
            IsUnsupportedSiteTemplate = 5.0
            # Language mismatches or unknown language metadata require readiness review.
            TemplateLanguageReviewRequired = 0.5
            # Subsites are supported in SharePoint Online, but modern SharePoint favors one site
            # collection per unit of work, connected by hub sites. A large or deep hierarchy is a
            # restructuring topic to plan, not a blocker, so it is weighted lightly and is not in
            # BlockingSignals. SubsiteCount counts the webs below the root web and MaxSubsiteDepth
            # the deepest level (1 = directly below the root web).
            SubsiteCount = 0.05
            MaxSubsiteDepth = 0.25
            # InfoPath forms (retired, no SharePoint Online equivalent) must be rebuilt in
            # Power Apps. Weighted heavily and listed as a blocking signal below.
            InfoPathFormCount        = 3.0
            # IRM-enabled lists and libraries require records-protection remediation
            # before migration.
            IrmEnabledListCount      = 2.5
            # Large-content risk signals (SMAT parity scope).
            IsLargeSite              = 1.5
            LargeListCount           = 0.5
            LargeListViewCount       = 0.5
            CheckedOutFileCount      = 0.05
            # Excel workbooks that SharePoint Online does not open in the browser are migrated: the
            # signal says whom to warn, it does not move a site collection to a worse category.
            LargeExcelFileCount      = 0
            # Audience-targeted items and site notebooks are migrated, with another name for the notebook
            # and without the targeting: the signals say whom to warn and what to rebuild, they do not
            # move a site collection to a worse category.
            AudienceTargetedItemCount = 0
            SiteNotebookCount        = 0
            # The customized profile page of a My Site host does not migrate either: the signal says whom to
            # warn, it does not move a site collection to a worse category.
            CustomizedProfilePageCount = 0
            FileVersionCount         = 0.02
            SandboxSolutions         = 3.0
            CustomMasterPage         = 2.0
            # Modern pages ignore what makes a classic page look and work like yours, and migration
            # does not carry it over as such: an alternate CSS URL on a web, a list view that
            # renders with XSLT and a Script Editor or Content Editor web part that holds script
            # have to be redone (a site theme, view formatting, an SPFx web part). The opt-outs
            # of the modern list experience (a site collection or a web) and the lists forced to
            # the classic experience are settings of the farm, not a migration topic, and
            # ModernBlockerCount only brings the signals together for the reports, so none of
            # them weighs here.
            AlternateCssUrlCount     = 0.5
            XsltListViewCount        = 0.25
            ScriptWebPartCount       = 0.5
            ClassicExperienceOptOutCount = 0
            ClassicExperienceListCount = 0
            ModernBlockerCount       = 0
            EventReceivers           = 1.5
            UniquePermissionsCount   = 0.01
            SizeGB                   = 0.02
        }

        # Optional: the most that one signal can add to the score of a site collection. There is no
        # cap by default. With a large value, a signal can add more than the Complex threshold on its
        # own (the Score drivers section of the HTML report gives the share of each signal). A cap
        # lower than that threshold (see Thresholds) keeps such a signal from making a site
        # collection Complex on its own. Each key must be a signal of Weights above, and each value
        # a number greater than 0. For example:
        # Caps = @{
        #     EventReceivers = 4
        # }

        # Score thresholds that promote a site to the next category.
        Thresholds = @{
            Moderate = 1.0
            Complex  = 6.0
        }

        # Signals that force category 4 (Blocking) regardless of the score.
        # UsesFullTrustCode marks a site that activates a feature from a custom
        # full-trust solution (a WSP deploying a global assembly): not portable to
        # SharePoint Online as-is.
        BlockingSignals = @(
            'UsesCustomFarmFeature'
            'UsesFullTrustCode'
            'InfoPathFormCount'
            # FBA on any zone requires identity/authentication remediation for SPO.
            # This is a configured capability, not a measurement of active users.
            'HasFbaZone'
            # A NoAccess lock makes the site unreadable: the migration tools skip it until it
            # is unlocked. NoAdditions and ReadOnly locks only restrict changes, so they are
            # reported (IsLockedSite) but not blocking.
            'HasNoAccessLock'
            # IRM protection on lists/libraries requires migration remediation.
            'IrmEnabledListCount'
            # Unsupported templates are not migration targets as-is.
            'IsUnsupportedSiteTemplate'
            # External lists depend on BCS, which is retired in SharePoint Online: they cannot be
            # recreated there and the scenario needs a replacement such as Power Apps. The site
            # itself can still be migrated; remove this entry to treat the replacement as
            # remediation of a Moderate or Complex site instead of a dedicated project.
            'ExternalListCount'
        )
    }

    # -------------------------------------------------------------------------------
    # Migration wave plan (consumed by Group-SPSMigrationWave)
    #
    # Each site is assigned to a wave from its complexity category. The migrated unit
    # is the site collection, so waves are planned per site by complexity - content
    # databases are an on-premises storage concern with no SharePoint Online
    # equivalent and are not used here.
    #
    # Each entry lists the categories it groups. The default below is one wave per
    # category; to put every non-blocking site in the first wave instead, use:
    #   @{ Wave = 1; Name = 'Migrate now'; Categories = @(1, 2, 3) }
    #   @{ Wave = 2; Name = 'Projects';    Categories = @(4) }
    # A site whose category is not listed lands in an 'Unassigned' bucket. A site whose
    # assessment failed is in 'Not assessed', and a Simple site (category 1) whose assessment
    # is partial is in 'Needs review', whatever the entries say: what could not be read counts
    # as 0, so it waits there until it is read in full.
    # -------------------------------------------------------------------------------
    MigrationWaves = @(
        @{ Wave = 1; Name = 'Quick wins'; Categories = @(1) }
        @{ Wave = 2; Name = 'Light remediation'; Categories = @(2) }
        @{ Wave = 3; Name = 'Rebuild'; Categories = @(3) }
        @{ Wave = 4; Name = 'Projects / blockers'; Categories = @(4) }
    )
}

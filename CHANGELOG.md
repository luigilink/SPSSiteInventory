# Change log for SPSSiteInventory

The format is based on and uses the types of changes according to [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.4.0] - 2026-12-23

### Added

- A new optional `Collectors` section of the settings, with `Exclude`, a list of the signals whose collection is
  skipped to speed up the scan of a very large farm (`FileVersionCount`, `CheckedOutFileCount`, `HtmlFileCount`,
  `LargeExcelFileCount`, `SiteNotebookCount`, and `AudienceTargetedListCount` or `AudienceTargetedItemCount`, which
  one scan gives together). The names are validated when the settings are loaded: an unknown name is rejected, and
  so are `Workflow2010Count` and `InfoPathFormCount`, which are mandatory. A skipped signal is not collected, which
  is not the same as 0: its count and examples are empty in the CSV and JSON files, the new `NotCollectedSignals`
  column names it (like `LowerBoundSignals` does for a capped scan), the HTML report shows "Not collected" and says
  how many site collections did not collect it, leaves them out of the share of the risk indicator of that signal
  and never says that no site collection has it (it lists it as not known), and the reasons of the score say
  `not collected: <signal> (not scored)` when it has a weight or is blocking, so that a 0 never means "not looked
  at". A skipped signal that has a weight or is blocking raises a warning, and the log lists the skipped collectors.
  A skipped collector does not make the assessment `Partial`. Without the section nothing changes:
  `NotCollectedSignals` is empty and the outputs are the same as before. (#156)
- A new optional `EventReceivers` section of the settings, with `IgnoreAssemblies`, a list of assembly names or
  wildcard patterns (matched without regard to case against the name of the assembly and its full name) whose event
  receivers are left out of the `EventReceivers` signal, and so out of the score. An antivirus or a backup agent
  registers its receivers on the lists of every site collection, so that one assembly could make almost all the
  receivers of a farm and most of the score of the signal. The names are validated when the settings are loaded: an
  empty name, one made only of wildcards and one that is not a valid pattern are rejected. An ignored receiver is
  not lost: the new `IgnoredEventReceivers` column counts it for each site collection, the event receivers report
  lists it with the new `Ignored` column set to `True`, and the HTML report shows the ignored assemblies in a table
  of their own. When one assembly that is not ignored makes more than half of the receivers of a farm (at least 100),
  the log warns, names it and gives the line to add to the settings. Without the section nothing is ignored, and the
  signal, the score and the reports are the same as before (`IgnoredEventReceivers` is 0). (#162)
- The custom farm features that a site collection activates are now named. `UsesCustomFarmFeature` and
  `UsesFullTrustCode` said that a site collection activates a feature of a custom farm solution, and not which one,
  so the site collections could not be grouped by the kind of space they are. The new `CustomFarmFeatureCount`,
  `CustomFarmFeatureSolutions` and `CustomFarmFeatureExamples` columns give the number of features, the farm
  solutions behind them and up to five of them, and the new `*-custom-farm-features-*` CSV and JSON files have one
  row for each feature and scope that a site collection activates (its id, name, title and scope, the farm solution
  that ships it, whether that solution is full-trust code, the number of activations and the first web): a feature
  of Web scope is one row with the number of webs, so the files stay small. The HTML report gets a *Custom farm
  features* section, by farm solution and by feature, and the detail of a site collection names its features and
  solutions. The title is the one that SharePoint gives (the farm-solution JSON file has a new `FeatureDetails`
  with the id, name, title and scope of the features of each solution), or the one of the inspected package when the
  farm gives none. The score and the two flags do not change. The features of every web are now read also once both
  flags are raised, because they are listed: the collections of features of the webs were already read. (#163)
- A new optional `WebReport` section of the settings, with `Enabled` (default `$false`), turns on the web report: one
  row for each web of every site collection, the root web included, so that a migration that gives every subsite a site
  of its own has the list of the sites to create. The scan reads the webs a second time, in a phase of its own after the
  collection of the signals (the new `Get-SPSWebInventory` reads the webs of one site collection), and the new
  `*-webs-*` CSV and JSON files give, for each web, its URL and title, its depth, its relative URL and its parent, its
  template and language, whether it has unique permissions, the date of its last item, its lists and libraries, the
  custom farm features that it activates (see #163) and the time that it took to read it. A value that cannot be read
  is empty and the row is marked partial, never 0. A site collection whose webs cannot be listed (one that is locked
  with NoAccess, for example) is a warning of the log and gets one row, for its root web, that says so. The manifest
  lists the files and has `Summary.WebCount`; the log gives the time of each site collection and the slowest webs, and
  warns for a site collection whose rows do not match its `SubWebCount`. The HTML report is not changed, and the size
  of a web is not read. The value must be `$true` or `$false`, and a setting other than `Enabled` is rejected when the
  settings are loaded. Without the section nothing changes: no web file is written and the webs are read once. (#164)
- A new `MaxItemsForCheckedOutFileScanPerLibrary` setting of `LargeContentThresholds` (2000 by default) caps the
  checked-out files that `CheckedOutFileCount` reads in each document library, so that the time spent on a library that
  has a lot of them is bounded, as it already was for the scans of the file versions, the Excel and HTML files, the audience
  targeting and the notebooks. The files that SharePoint lists as checked out and the files that a query finds are kept
  together, each file once, up to the cap. A library that has more leaves the count a lower bound: `CheckedOutFileCount`
  is named in `LowerBoundSignals` (first in the list), the example of that library says `at least`, a warning says where
  the scan stopped and which setting to raise, and the site collection stays complete. A library that has more than 2000
  checked-out files, whose count was exact, now gives a lower bound: raise the setting to count them all. The reports of
  a farm that has fewer checked-out files than the cap in every library do not change. (#157)
- A new optional `LightScan` section of the settings, with `AboveSizeGB` and `Exclude`, reads the site collections that
  reach a size with a light profile. On a very large farm a few site collections hold most of the content, and the
  collectors that read the files of every library take most of the time there. A site collection whose size (the
  `SizeGB` of the inventory, which is known before it is opened) is at or above `AboveSizeGB` is read without the
  collectors that `Exclude` names (the names of `Collectors.Exclude`), in addition to those of `Collectors.Exclude`, and
  the other site collections are read in full. The skipped signals are not collected, which is not the same as 0, and
  the reports say so as they do for `Collectors.Exclude`: `NotCollectedSignals`, "Not collected" in the HTML report, and
  `not collected: <signal> (not scored)` in the reasons of the score. The new `ScanProfile` column says `Light` or `Full`
  for each site collection, the HTML report has a "Scan profile" row in the detail of a light site collection and a line
  in its summary box (how many site collections, the content that they hold and its share of the inventory), and the
  manifest has `Summary.LightScanSiteCount`. The assessment of a light site collection is not `Partial`. Before the scan,
  the log says how many site collections reach the size and which share of the content they hold, so that the threshold
  can be moved, and warns for a skipped signal that has a weight or blocks. A section that has a setting must be
  complete, and it is checked when the settings are loaded: `AboveSizeGB` is a number greater than 0, `Exclude` names at
  least one collector that can be skipped, and any other setting is rejected. A site collection whose size is not known
  is read in full. Without the section nothing changes: every site collection is read in full and `ScanProfile` is
  `Full`. (#157)

### Changed

- Recognizing the provisioned permission levels without their name was investigated and is not done: the
  Id, base permissions and description of a level cannot tell a level that SharePoint provisions from a
  custom one reliably, and matching on them would hide custom levels. The levels are still recognized by
  name (`PermissionLevels.BuiltInNames`); the Configuration wiki page and the code say why. (#136)

### Fixed

- A Workflow Manager that is not connected, or that cannot be read, is no longer reported as 0 workflow.
  `Workflow2013Count` and `Workflow2013RunningInstanceCount` stayed at 0 when Workflow Manager was not connected to the
  web application of a site collection (and the running instances when their API was missing), so that a 0 did not
  prove that a farm had no SharePoint 2013 workflow (#134). They are now not collected there, as for a collector that the
  operator skips: they are empty and not 0 in the CSV and JSON files, `NotCollectedSignals` names them (the
  `*-workflows-*` file, which holds them, gets that column), the HTML report shows "Not collected" in the detail of
  the site collection, leaves the site collections out of the share of the risk indicator of the running instances,
  and says in a box of its summary how many site collections could not read Workflow Manager and what to do (connect
  the web application to it, or repair the connection), and in another box how many only lack the running instances
  because their API is not available there, which the connection does not change. The reasons of the score say `not
  collected: <signal> (not scored)` when the signal has a weight, and the manifest has the new
  `Summary.WorkflowManagerUnreadSiteCount`, for the site collections that could not read Workflow Manager. The log
  warns once for each web application whose Workflow Manager is not connected, with the first site collection where it
  was seen. A Workflow Manager that is not connected (`IsConnected` is false) does not make the assessment `Partial`, so
  that the category, the wave and the score of the site collections of a farm that has none do not change. One that
  cannot be checked or read (the manager cannot be created, `IsConnected` cannot be read, or the read fails) still makes
  it `Partial`, with a warning that gives the reason, because nobody knows then whether it is connected, and the site
  collection no longer gets the partial sum of the webs that were read as a count. Once a web cannot be read, the other
  webs of the site collection are not asked. A farm that has no Workflow Manager shows empty cells where it showed 0:
  read the columns by name, and take an empty value for not collected. A 0 in these columns now always means that none
  was found. (#134)

## [2.3.1] - 2026-11-23

### Changed

- The Configuration wiki page gives the French names of the permission levels that SharePoint provisions
  (View Only, Approve, Manage Hierarchy, Restricted Read and Restricted Interfaces for Translation), to
  put in `PermissionLevels.BuiltInNames` on a farm with a French interface, where they are otherwise
  reported as custom permission levels. The levels are still recognized by name: recognizing them in any
  language, without a list, is not done yet. (#136)

### Fixed

- The farm-solution report gave a wrong `FeatureCount`, and no `FeatureIds` or `FeatureScopes`, on a real
  farm: a solution that registers six features and one that registers none both gave 1. The map read the
  features from `SPSolution.DeployedFeatures`, a property that a farm solution does not have, and took the
  empty value for one feature. The features of a solution are now the feature definitions that the farm has
  registered for it (`Get-SPFeature -Limit All`, matched on `SolutionId`, counted once by id although the
  farm has one definition for each compatibility level). They are read once for all the solutions, and when
  the farm does not give them the scan warns and the counts stay at 0. The log line that ends the
  farm-solution map says how many features of custom solutions, and of full-trust code, the site collections
  are matched against. A solution that is added and not deployed has none, as SharePoint registers the
  features when it deploys the solution: its package says which ones it would register. As the ids were
  always empty, `UsesCustomFarmFeature` and `UsesFullTrustCode`, which are built from them, were never
  raised. They now are, for the site collections that activate a feature of a custom solution, so the scores
  and the categories of a farm that has such solutions change: the two signals block in the example
  configuration for a migration to SharePoint Online, and weigh 2.0 and 4.0 in the on-premises one. The
  `Difference` column of the package report no longer shows a false difference on the number of features of
  a deployed solution. (#131)
- `ContainsWebApplicationResource` of the package inspection is now `True` for a package that lists its
  application resource files with the `App_GlobalResourceFile` element, which the Visual Studio SharePoint
  tools write, and not only with `ApplicationResourceFile`. The solution schema allows both under
  `ApplicationResourceFiles`, and every element of that group is counted now, whatever its name. The flag
  is in the solution package CSV and JSON files; the comparison with the farm solution does not use it.
  (#151)

## [2.3.0] - 2026-11-23

### Added

- The scan says how long it takes, so that the duration of a large farm can be estimated from a small
  one. The log gives one line for each site collection, with its number, its duration, its assessment
  status and its URL (`Site collection 5/34 done in 38 s (Complete): https://...`), also for one that
  failed, then the average and the three slowest when the collection ends. It gives one line when each
  phase of the run ends (loading the settings and the SharePoint commands, the farm-solution map, the
  inspection of the packages, the enumeration of the site collections, the collection of the signals,
  the processing of the results, the three farm-wide reads and the reports), and the last line of the
  log gives the total and the phases. The manifest has a new `Timing` object: `StartedAt`, `ScanSeconds`
  (from the start of the run until the first report is written, so without the time that the reports
  take, which only the log gives),
  `Phase` (the name and the seconds of each phase) and `Site` (the URL, the seconds and the assessment
  status of each site collection, in the order they were read). `Timing` is `null` when
  `Export-SPSInventoryReport` is called without its new `-Timing` parameter, which is the last one, so
  that a call that gives the older parameters by position keeps its meaning. The reports and the other
  fields of the manifest do not change, and `ReportPackVersion` stays `1.0`. The Usage wiki page says
  it. (#139)
- The HTML report has a *Score drivers* section, between the migration wave plan and the inventory
  table, with a link in the navigation. A signal that has a large weight and a large value can hold
  most of the score, which nothing in the report showed: on a real farm one signal was about 90% of
  the score, and the categories had nothing between them. The section gives, for each category, its
  site collections, its lowest and highest score, the signals that weigh most in it with their share,
  and the blocking signals that set it, and, for each signal (the ten that weigh most), its site
  collections, its share of the score and the site collections where it weighs most. When one signal
  holds half of the score or more, a note says so and points to its weight, or to a cap, in the
  Scoring section of the settings. The numbers are read from the `Reasons` of the records, which
  already say what each signal added, so the inventory files, the scores and the categories do not
  change, and the section needs no setting. The `Reasons` round each contribution to two decimals, so
  the site collections whose score has no readable signal (every contribution is `+0`) are counted in
  a note and left out of the shares (the section is there for that note even when no signal can be
  read at all). A weight below 0 gives a contribution below 0: the shares are parts of the sum of the
  sizes of the contributions, so that it has a negative share, and the signals are ordered by size.
  (#138)
- An optional `Scoring.Caps` setting limits what one signal can add to the score of a site collection:
  a contribution above its cap is cut to it, so that a signal with a large value cannot, on its own,
  put a site collection above a threshold of the categories when its cap is below that threshold.
  There is no cap by default, and nothing changes without one. A cap is a number greater than 0 that
  names a signal of `Scoring.Weights`: the settings are refused otherwise, because a misspelled name
  would cap nothing. The reason of a site collection says when a cap acted
  (`EventReceivers=121 (+4, capped from 181.5)`), the signal table of the *Score drivers* section
  counts those site collections in a *Capped in* column, and the log of the scan lists the caps in
  force. Both example settings have a `Caps` block in comments, and the Configuration wiki page says
  how a cap and the thresholds go together. (#138)

### Changed

- A scan that stops at its cap no longer makes the site collection `Partial`. The file version, page
  layout, web part, HTML file, Excel file, audience targeting and site notebook scans each read at
  most `LargeContentThresholds.MaxItemsFor...` items of a library or of a list, and reaching that
  cap marked the whole site collection partial: on a real farm, 7 site collections out of 34 were
  partial for the file version scan alone, and a Simple one waited in the `Needs review` wave for a
  known limit although all its other signals were read. Reaching a cap means "at least this many",
  so the count is now a lower bound, and the site collection stays `Complete`, keeps its category
  and its wave, and has the warning that says where the scan stopped. The new `LowerBoundSignals`
  column of the inventory, and of the `*-publishing-*`, `*-permissions-*`, `*-large-content-*` and
  `*-collaboration-*` files, names the signals whose count is a lower bound (`FileVersionCount`,
  `PublishingPageLayoutCount`, `ScriptWebPartCount`, `HtmlFileCount`, `LargeExcelFileCount`,
  `AudienceTargetedListCount`, `AudienceTargetedItemCount` and `SiteNotebookCount`), separated by
  semicolons, and is empty when there is none. The HTML report shows these counts as "at least" in
  the detail of a site collection, and its summary says how many site collections reached a cap and
  for which signals. The *Modern experience readiness* section and `ModernBlockers` say it for the
  script web parts: the section tells in how many site collections the web part scan reached its
  cap, where a script web part may have been missed, and `at least` goes before their number. A scan
  that cannot read (an error, a list that cannot be opened) still makes the site collection
  `Partial`, and a site collection can be both. The values and the weights of the signals do not
  change, and the cap of the alert rows (`MaxAlertRowsPerSite`) is not part of this:
  `SharePointAlertCount` stays exact and the rows that are cut still make the site collection
  partial. A site collection that was partial only because of a cap is complete now, so a farm
  reports fewer partial site collections and fewer in the `Needs review` wave, and the
  `AssessmentPartial` alert is not raised for them. The Usage and Configuration wiki pages and the
  example configuration files say it. (#137)

## [2.2.0] - 2026-11-17

### Added

- The main scan offers the offline inspection of the WSP packages. `Invoke-SPSSiteInventory.ps1` has
  an optional `-ExportSolutionPackage` switch: the scan saves the package of every farm solution
  (`SolutionFile.SaveAs`) in a temporary folder of the account that runs it, inspects the packages,
  and removes the folder as soon as they are read, also after an error or Ctrl+C (a killed process
  leaves it: the log gives its path when the packages are saved, and a warning repeats it at the end
  when the removal failed). None goes in the reports folder, which is the one that is zipped and
  sent: only what the inspection found reaches the reports. The `PackagePath` of such a package says
  `(saved from the farm)`, and the temporary folders are taken out of the text of the records, such
  as the reason that a package could not be read, because the files are sent and a path would show
  the profile of the account. A package that cannot be saved is a warning, not the end of the scan.
  It also has an optional `-SolutionPackagePath` parameter (WSP files, folders that hold some, with
  their subfolders, or folders of expanded packages) for the packages that you already have, which
  you save from the farm with `$_.SolutionFile.SaveAs(...)`; the two can be combined. The packages
  are inspected with `Get-SPSSolutionPackageInfo` right after the farm-solution map and before the
  scan, so that a wrong path shows at once, and are matched to the farm solutions.
  `Export-SPSInventoryReport` has a new `-SolutionPackages` parameter: it writes the
  `*-solution-packages-*` CSV and JSON files and the `*-solution-assemblies-*` CSV file, lists them in
  the manifest (`Files.SolutionPackagesCsv`, `Files.SolutionAssembliesCsv`, `Files.SolutionPackagesJson`)
  with the number of packages and of those that are not read in full (`Summary.SolutionPackageCount`
  and `Summary.SolutionPackageIssueCount`, null when no package was inspected), and adds a *Solution
  packages* section to the HTML report, after the farm solutions: what each package holds (custom or
  Microsoft, full-trust code, assemblies, features, .NET framework), the farm solution it matches and
  what differs, the packages that could not be read in full first, and the farm solutions that no
  inspected package matches. A package that cannot be read is a warning, not the end of the scan.
  `Export-SPSSolutionPackageReport` has an optional `-Timestamp` parameter, which the report pack
  uses to give the package files the time stamp of its other files.
  Without either parameter, the scan ends by telling how to inspect the packages when the farm has
  solutions. The new `-SolutionPackages` parameter of `Export-SPSInventoryReport` comes after the
  parameters of 2.1.0, so that a call that gives them by position still works. The Getting Started,
  Usage and Inspecting WSP packages wiki pages say it. (#135, #143)
- The report says what the `EventReceivers` signal counts. SharePoint registers one receiver per
  event type and per list, so a class that listens to six events on a hundred lists counts 600, and
  the report did not say which receivers they were. A site collection now has `EventReceiverExamples`
  (up to five assemblies and classes, the largest first, with the number of receivers and lists, the
  first list and the solution that ships the assembly), the HTML detail of a site collection shows
  it, and the report has a *Custom event receivers* section by assembly (versions, classes,
  receivers, site collections and solution). `Export-SPSInventoryReport` has a new
  `-EventReceiverClasses` parameter that writes `*-eventreceivers-*` CSV and JSON files, one row per
  assembly and class in each site collection (up to 200 for a site collection: `EventReceivers` stays
  exact and a warning says when rows are left out), and lists them in the manifest
  (`Files.EventReceiversCsv`, `Files.EventReceiversJson`). When the WSP packages are inspected
  (`-ExportSolutionPackage` or `-SolutionPackagePath`), each assembly is matched to the package and
  the farm solution that ship it, by its name and its public key token (`SolutionMatch`:
  `NotChecked`, `None`, `AssemblyNameAndKey`, `AssemblyName`). The HTML section says how many
  receivers its table accounts for when that is fewer than the `EventReceivers` column (a site
  collection keeps its first 200 assemblies and classes, and one whose detail could not be built has
  none), and a receiver that cannot be grouped is a warning that leaves the signal and the rest of
  the site as they are. The new parameters of `Export-SPSInventoryReport` and of the assessment come
  after the existing ones, so that a call that gives them by position still works. The value of
  `EventReceivers` and its weight do not change; only the receivers of lists and libraries are read,
  as before. The Usage, Configuration and Inspecting WSP packages wiki pages say it. (#132)
- The report says what the `Workflow2010Count` and `Workflow2010RunningInstanceCount` signals count.
  The totals did not say which workflows they were, so the site owners could not be told which list
  or library to look at, and the counts could not be checked. A site collection now has
  `Workflow2010Examples` (up to five associations, the counted ones with the most running instances
  first: the workflow, its list or library and its web, and its running instances), the HTML detail
  of a site collection shows it, and the report has a *Workflow associations* section (up to 200
  rows). `Export-SPSInventoryReport` has a new `-WorkflowAssociations` parameter that writes
  `*-workflow-associations-*` CSV and JSON files, one row for each classic workflow association of
  a web, a list or a library, and lists them in the manifest (`Files.WorkflowAssociationsCsv`,
  `Files.WorkflowAssociationsJson`). `Counted` says whether the association is in
  `Workflow2010Count`: a previous version of a workflow, which SharePoint keeps as an association of
  its own, is not, but its running instances are in `Workflow2010RunningInstanceCount`, so the
  counted rows of a site collection add up to the first count and all its rows to the second (each
  association is read once, for the total and for its row, so that they agree even when instances
  start or finish during the scan). The rows of the previous versions stop at 1000 for a site
  collection (the counts stay exact, and a warning says so), and the detail never changes the
  counts: a name that cannot be read is a warning, not a workflow with no name. The workflow
  dataset of the report pack gains `Workflow2010Examples`. The HTML section says how many associations
  and running instances its table accounts for when that is fewer than the two columns (a site
  collection whose detail could not be built is missing). The values and the weights of the signals
  do not change. The Usage, Configuration and Lab Testing wiki pages say it. (#133)

## [2.1.0] - 2026-10-30

### Added
- SMAT profile-migration parity. The new `Get-SPSProfilePropertyMapping` reads the profile property
  mappings of the User Profile service applications once for the farm, as the SMAT Custom Profile
  Property Mappings report does: one row per mapping, with the connection and its type, the profile
  property with its display name and length, the attribute it is mapped to, the direction (import or
  export) and the number of profiles that have the property. The service is found through the service
  application proxy group of each web application and read with the configuration manager of the User
  Profile service through the service context of that group. A service context binds the default User
  Profile proxy of its group, so that proxy identifies the service: web applications that share it report
  it once, and a group with several proxies is read through its default one. The mappings of a connection are
  read from its `PropertyMapping`, and those of an Active Directory import connection, which is the default
  of SharePoint Server 2016 and later and has none, from the non-public method that SharePoint uses for
  them. Every mapping is listed, and each row says whether SharePoint Online fills the property
  (`SynchronizedInSharePointOnline`, from the fixed list that Microsoft documents, by the internal name of
  the property and never by its display name) and whether SharePoint ships it (`BuiltInProperty`, from
  `PropertyConstants`): a mapping of a property that is neither is a
  custom one, and raises the new `ProfilePropertyMapping` alert (Low, once per connection, with the
  number of its mappings). The report reaches a `-profilemappings-` CSV and JSON, the manifest
  (`Summary.ProfileInventoryComplete`, `Files.ProfileMappingsCsv` and `Files.ProfileMappingsJson`) and a
  profile property mapping section of the HTML report, which lists the custom mappings first. A web
  application, a connection or a mapping that cannot be read, which includes a missing permission on the
  User Profile service application, a User Profile proxy that is the default of no proxy group that was
  read, and the list of the properties that SharePoint ships when it cannot be read, mark the report
  partial: the new
  `ProfilePropertyMappingInventoryPartial` alert, the manifest and a note in the HTML report say so. The
  profile property names that SharePoint Online fills, the members of the objects of the service and the
  meaning of the number of profiles are checked on the first run on a farm. (#46)
- The customized profile page of a My Site host is now a signal of its own: `CustomizedProfilePageCount`
  (1 when the `Person.aspx` of the root web of a site collection of the template `SPSMSITEHOST` is
  customized, ignoring the edits of the System Account like the customized pages do) and
  `CustomizedProfilePageExamples`. It reaches the CSV, the JSON, the `-collaboration-` dataset, a risk
  indicator and the details of the HTML report, weighs nothing in either example configuration, and raises
  the new `CustomizedProfilePage` alert (Low), which is only about a migration in the `SharePointOnPrem`
  mode: SharePoint Online has a profile experience of its own that cannot be customized. The web parts
  that a browser adds or moves, and the personalization of a user, do not customize the page and are not
  seen: SMAT compares the page with a default that is not published. The lab has a scenario for it. (#46)
- SMAT parity for the collaboration features that migrate without the data that makes them work. The
  inventory counts the list items that target an audience (`AudienceTargetedItemCount`, with
  `AudienceTargetedListCount` and `AudienceTargetedExamples`): the Target Audiences column, which a
  list has once audience targeting is enabled on it and a Pages library has from the start, is not
  empty. The column is found by its ID and not by its name (it is `Audience` in a Pages library), its
  value is read as the three parts that SharePoint stores (the IDs of the audiences of the User
  Profile service, the distribution lists and the SharePoint groups), and an audience is shown by its
  name when the audience manager can give it and by its ID when it cannot, as the SMAT report does.
  The audience data does not migrate, so the items are shown to every reader afterwards. Hidden lists
  and the system catalogs are skipped, and at most
  `LargeContentThresholds.MaxItemsForAudienceTargetingScanPerList` items (2000 by default) are read in
  each list, whatever their value, because how a query behaves on the column is not documented: a list
  above the cap makes the site collection partial. The inventory also counts the site notebooks
  (`SiteNotebookCount`, `SiteNotebookExamples`): the OneNote notebooks of the Site Assets library
  whose name ends in Notebook, as the SMAT scan reads them (SMAT also leaves out an empty notebook: the
  inventory does not test that), which are migrated under another name so
  that the links to them break (at most `MaxItemsForNotebookScanPerLibrary` folders are read). Both
  signals reach the CSV, the JSON, a new `-collaboration-` dataset of the report pack
  (`Files.CollaborationJson`), a risk indicator and the details of the HTML report, weigh nothing in
  either example configuration and raise the `AudienceTargeting` (Medium) and `SiteNotebook` (Low)
  alerts, which are two of the alerts that are only about a migration in the `SharePointOnPrem` mode.
  A column, a list or a library that cannot be read marks the site collection partial instead of
  counting for nothing. The lab has two scenarios, `audience-targeting` and `site-notebook`. (#47)
- SMAT Secure Store parity: the new `Get-SPSSecureStoreApplication` reads the Secure Store target
  applications of the farm once, through the service application proxy group of each web
  application and the service context of that group, for the default partition, so a web
  application without any site collection is read too. Web applications that share a Secure Store
  proxy report its applications once. The row has the name (the target application ID), the display
  name, the contact e-mail address, the type, the credential management URL and the ticket
  time-out, like the SMAT report; the fields of the applications and the credentials are never read.
  The report reaches a `-securestore-` CSV and JSON, the manifest (`Summary.SecureStoreInventoryComplete`,
  `Files.SecureStoreCsv` and `Files.SecureStoreJson`) and a Secure Store section of the HTML report,
  which leaves the contact e-mail address out because it is personal data. A service context binds the
  default Secure Store proxy of its group, so that proxy identifies the store: a group with several
  proxies is read through its default one. A web application, a proxy or an application that cannot be
  read, a Secure Store proxy that is the default of no proxy group that was read, or a default that cannot
  be told, marks the report partial: the new
  `SecureStoreInventoryPartial` alert, the manifest and a note in the HTML report say so. The new
  `SecureStoreApplication` alert is Low, one per target application: the applications are not
  migrated to SharePoint Online, the ones that are still needed have to be created again as Group
  Restricted applications, and the credentials have to be entered again. In the `SharePointOnPrem`
  mode it is one of the alerts that are only about a migration. The member names of the object that
  `Get-SPSecureStoreApplication` returns are not documented: the first run on a farm confirms them,
  and the warning of a row that cannot be read lists the members that the object has. (#49)
- The HTML report is split in several pages for a very large farm. Up to `Report.HtmlSplitThreshold`
  site collections (default 3000, about 5 MB) it stays one file; above, the entry page, named like
  the single file, keeps the summary, the risk indicators, the alerts, the wave plan and the detail
  sections, and the table of the site collections moves to pages of at most `Report.HtmlRowsPerPage`
  of them (default 500, about 1 MB), one series per category, worst first, named after the entry page
  (`...-sites-blocking-1.html`). Every page has the same header and navigation, a search box, sortable
  columns and the details of each site collection, and is as self-contained as the single file, with
  relative links only, so the folder can be moved, zipped and sent. A risk indicator of the entry page
  is a link to the first table page that has a site collection that raises it, with the filter in the
  address (`#ind=large-lists`); that page links to the previous and the next page that have the
  indicator. With 30,000 site collections: 62 files, the largest 1.3 MB, the entry page 42 KB, and a
  filter takes a few milliseconds. The manifest lists the pages (`Files.InventoryHtmlPages`), and
  `ConvertTo-SPSInventoryHtml -FileName` returns the pages as objects (the report is still a string
  without it). (#105)
- Offline inspection of WSP packages, with no farm and no SharePoint command:
  `Get-SPSSolutionPackageInfo` expands a WSP (a cabinet) with `expand.exe` (or `cabextract` off
  Windows), or reads a package that is already expanded, and reports what the farm solution only
  shows as booleans. It reads the strong name and the public key token of every assembly, so a
  package is custom or Microsoft on its assemblies and not on the name of the solution. A token
  only counts when the strong-name signature of the assembly is valid (`SignatureStatus`): the
  token is a hash of the public key that the assembly declares, and an assembly that is
  delay-signed with the public key of Microsoft, or altered after it was signed, carries it too,
  so it is custom and the package says why. It also reads the
  feature ids and scopes even when the solution is not deployed (the farm reports no feature for
  it), the features that have a receiver, where the assemblies are deployed, the safe controls, the
  code access security policy, the kind of elements that the features provision, and the .NET
  framework that the DLLs were built for (custom assemblies built for .NET 3.5 or before are
  counted). A DLL that was not assessed (above the size limit, not a valid image, a name that
  could not be read) makes the package `Partial` and counts as custom, and a hidden DLL is
  assessed like the others. With `-FarmSolutionMap` it matches each package to the farm solution
  and lists the differences. `Export-SPSSolutionPackageReport` writes a CSV per package, a CSV per
  assembly and a JSON file. The package is not trusted: the cabinet is copied to a folder of its
  own and that copy is what is checked (a file name that goes up with `..`, too many files, too
  large a size) and expanded, so that what is checked is what is expanded whatever happens to the
  original meanwhile, and `Sha256` is that of the copy. A location in a manifest, `manifest.xml`
  and the DLLs that are found in a folder must stay in the package: the case counts except on
  Windows, and a symbolic link or a junction is never followed. The DLLs are read as bytes and
  never loaded, and the XML is read with the DTD switched off. See the wiki page "Inspecting WSP
  packages (offline)". (#21)
- A target mode, `TargetMode`, so that the same inventory can plan the modernization of a farm
  (the classic experience to the modern one, where the site collections run) and not only a
  migration to SharePoint Online. `SharePointOnline` is the default, also when the setting is
  missing, and nothing changes for a settings file of an earlier version: its reports are the same
  as before. `SharePointOnPrem` names the four categories *Modern-ready*, *Light remediation*,
  *Rebuild (SPFx)* and *Blocked* (their numbers, 1 to 4, and the scores do not change), names the
  pages of a split HTML report and the default waves after them, words the HTML report as a
  modernization report (header, wave plan, the meaning of the high-severity signals), and does not
  raise the log warnings that are about the blockers of a migration. The mode is recorded in the
  manifest (`Summary.TargetMode`). The mode is validated when the settings are loaded: a value that
  is not one of the two names stops the run with the name of the file. A new example file,
  `inventory-settings.onprem.example.psd1`, ships the scoring of that question: full-trust code and
  custom farm features, which still run on the farm, weigh as code to rebuild with SPFx and no
  longer block, `InfoPathFormCount` stays the one blocker, and what belongs to a migration (FBA,
  unsupported templates, NoAccess locks, IRM, external lists, the term store, the subsite
  structure) weighs nothing, while it is still collected and reported. The readiness check
  compares the settings with the example of their mode. See the wiki page "Configuration". (#25)
- The inventory collects what keeps a site collection in the classic experience, in both target
  modes; with the custom master page, which it already collected, and the publishing signals they
  say why a site collection is not in the modern experience. `AlternateCssUrlCount` counts the webs
  that set an alternate CSS URL, `XsltListViewCount` the list views that render with a customized
  XSLT (a `XslLink` that is not a style sheet that SharePoint ships, or an `Xsl`; the personal views
  and the hidden views, in which the web parts keep their settings, are left out),
  `ScriptWebPartCount` the Script Editor web parts and the Content Editor web parts that embed a
  script or link to a file, on the home page of each web and on the pages of its Site Pages and
  Pages libraries (at most `LargeContentThresholds.MaxItemsForWebPartScanPerLibrary` pages per
  library, 200 by default),
  `ClassicExperienceOptOutCount` the site collection and the webs that opted out of the modern list
  and library experience, and `ClassicExperienceListCount` the lists whose experience is set to
  classic, each with its examples. `ModernBlockerCount` and `ModernBlockers` bring them together:
  the number of kinds of blocker, out of seven, and one text for the reports. They are columns of
  the CSV and JSON reports. A setting that cannot be read marks the site collection partial, with
  a warning, and is never taken for a site without the signal; a SharePoint that has no modern
  list experience, such as SharePoint Server 2016, has no list experience setting, and the count
  stays 0 without marking the site collection partial. The two example configurations weigh the
  signals: lightly for a migration to SharePoint Online, and as the work of modernizing a farm for
  `SharePointOnPrem`. The aggregate itself weighs nothing, or each blocker would count twice. The
  lab has five scenarios for them, and the wiki pages "Usage" and "Configuration" document them. (#25)
- The report of the `SharePointOnPrem` mode speaks of the modernization of the farm, not of a
  migration. The alert catalog has five new alert types for the signals of the modern experience
  (`AlternateCssUrl`, `XsltListViews`, `ScriptWebParts`, `ModernExperienceOptOut` and
  `ClassicExperienceLists`), raised in both modes, and the mode has a catalog of its own, with the same
  types in the same order. The alerts that are only about a migration to SharePoint Online (external
  lists and BCS, incoming e-mail, forms-based authentication, IRM, unsupported templates, SharePoint
  alerts, permission levels, large sites, checked-out files and file versions, the web application
  policies and the like) are `Low` and start by saying so, with the original text after it. The
  InfoPath forms and the SharePoint 2010 workflows stay `High`, with the date from which Microsoft no
  longer supports them in SharePoint Server Subscription Edition (14 July 2026) and a link to the page
  that says so; the full-trust code, which is rebuilt with the SharePoint Framework and runs until
  then, and the SharePoint 2013 workflows, whose engine SharePoint Workflow Manager replaces, are
  `Medium`; the classic pages, the add-ins, the large lists and the subsites have the words of the
  modernization. The risk indicators of the HTML report are ranked with the severities of the mode, the
  report has a *Modern experience readiness* section (how many site collections have a blocker, how
  many have each kind of blocker, and the 100 that have the most kinds), and the details of a site
  collection list its signals of the modern experience, in both modes. The wiki page "Alerts" documents
  the new alerts and the catalog of the mode. (#25)
- The inventory counts the Excel workbooks that SharePoint Online does not open in the browser, as the
  SMAT scan "Large Excel Files" does. `LargeExcelFileCount` counts the `.xlsx` files of the document
  libraries (the system catalogs are skipped) that are at least `LargeContentThresholds.LargeExcelFileSizeMB`
  large, 10 MB by default, and `LargeExcelFileExamples` lists up to five of them with their size. At most
  `LargeContentThresholds.MaxItemsForExcelFileScanPerLibrary` workbooks (2000 by default) are checked in each
  library; a library above it, or a size that cannot be read, marks the site collection partial. The new
  `LargeExcelFiles` alert (`Low`: the workbooks are migrated, the users are told) is raised in both modes,
  and in the `SharePointOnPrem` mode it is one of the alerts that are only about a migration. The signal weighs
  nothing in either example configuration, it is a column of the `*-large-content-*` dataset and of the CSV
  and JSON files, a risk indicator of the HTML report and a line of the details of a site collection, and the
  lab has a scenario for it. The SMAT scan "Long OneDrive URLs" is not covered, by decision: it needs the file
  paths of every personal site and the user principal name of each owner in the target, which belong to the
  OneDrive migration tooling (see the `Scope` section of the wiki page "Configuration"). (#48)

### Changed

- The risk indicators of the HTML report are a ranked list instead of a grid of 33 cards, 16 of
  them at 0 and all in red. Each signal that at least one site collection raises has a bar for
  the share of site collections, with the count and the percentage, grouped by the severity of
  its alert (High, Medium, Low, as in the alert catalog; a signal with no alert has its own
  severity), and the signals that no site collection raises are named on one line. A click on an
  indicator filters the inventory table to the site collections that raise it. The alerts are
  collapsible lines (severity, name, number affected) that open to show what the alert means,
  what to do and the reference, instead of a table of long texts. Each indicator exposes whether
  its filter is on (`aria-pressed`), and below 640 px the indicators and the alert lines reflow
  instead of making the page wider than the screen. (#90)
- The lab test script creates the lab site collections in a content database of its own
  (`<prefix>_Content`, or the name given with `-ContentDatabaseName`) and removes that database at
  the end when it holds nothing but the lab (its site collections and its deleted site collections:
  one that is not of the lab would be lost for good), so that a test run leaves nothing behind in
  the content database of the web application. The lab site collections that are not in the
  database, such as one that existed before it was created, are removed one by one, with their
  marker checked. When it cannot create the database it says why and falls back to the content
  database of the web application, which `-NoContentDatabase` asks for. (#88)
- `OutputFolder` is optional and empty in the example settings files. When it is empty, or missing, the
  reports go to a `Reports` folder next to `Invoke-SPSSiteInventory.ps1`, as the logs go to a `Logs`
  folder next to it; a value that is set keeps its behavior, so a settings file of an earlier version
  is not affected. The orchestrator creates the folder when the run starts and says which one it is, so
  that a folder that cannot be created stops the run before the scan and not when the reports are
  written. The readiness check looks at the same folder, and an empty `OutputFolder` is no longer an
  error: `Get-SPSReadinessCheck` has a new optional `-ScriptRoot` parameter for it, which
  `Test-SPSSiteInventoryReadiness.ps1` fills in. (#126)

### Fixed

- A site collection locked with `NoAccess` is now reported as `NoAccess`, as a blocker. SharePoint
  refuses to read anything from such a site collection, its lock flags included: they raise
  "Access to this Web site has been blocked" (0x81020071), which PowerShell turns into `$null`
  when a property is read the usual way, so the lock was reported as `Unknown`, `HasNoAccessLock`
  never fired, the `NoAccessSite` alert was never raised and the site collection landed in the
  Simple category. The flags are read in a way that keeps the error, and that error (or
  `IsReadLocked`, which still reads on such a site) is taken for the NoAccess lock. A flag that
  cannot be read for another reason leaves the state `Unknown`, marks the site collection partial
  and writes a warning. The site collection stays `Partial` because nothing else can be read in
  it. The lab scenario `lock-noaccess` now has to pass. (#83)
- `CustomMasterPage` is no longer reported for the My Site host. Its master page, `mysite15.master`,
  is the one that SharePoint provisions for the My Site templates, but only `seattle`, `oslo` and
  `v4` were recognized. The master page is now compared on its folder and file name in the master
  page gallery instead of on a part of the text, so a copy of `seattle.master` in another folder or
  a master page such as `contoso-v4.master`, which the old comparison took for the original, is
  reported. (#107)
- A Simple site collection whose assessment is partial is no longer put in the quick wins. What
  could not be read counts as 0 in its score, so a site collection that was only read in part
  could be categorized Simple and land in the first wave. It is now in a `Needs review` bucket of
  wave 0, like `Not assessed` and `Unassigned`, whatever wave the mapping gives to the category 1,
  until it is read in full. Its `Category` and `Score` are not changed, a site collection that was
  read in full is not affected, and a partial site collection of another category keeps the wave
  of its category. The wave plan of the HTML report has a `Partial` column that counts the
  partial site collections of each wave, the summary says how many Simple site collections wait
  in `Needs review`, and the `AssessmentPartial` alert says so. The lab has a `partial-simple`
  scenario (three alerts, with the cap of the alert rows lowered to 2) that must end in
  `Needs review`. (#106)
- A site collection whose root web cannot be read, such as one locked with `NoAccess`, is no
  longer reported with the template `#`, the language 0 and two alerts that mean nothing for it.
  PowerShell turns the exception of a property getter into `$null`, so `Title`, `WebTemplate`,
  `Configuration`, `Language` and `LastItemModifiedDate` of such a root web read as empty, and the
  template and the language that were made of them were `#` and 0. They are now read in a way that
  keeps the error, each on its own, so that what can be read is kept. What could not be read stays
  empty (`Template`, `TemplateLanguageLcid`), `TemplateCompatibility` is `NotCollected`,
  `TemplateLanguageReviewRequired` is empty, and one warning names the properties and the error.
  The `TemplateCompatibilityReview` and `TemplateLanguageReview` alerts, and the 0.5 of the score
  for the language, are no longer given for a value that was not read: the site collection is
  partial, and the `AssessmentPartial` alert says so. A root web that can be read is not
  affected. The lab scenario `lock-noaccess` checks it, with a new check that an alert is not
  raised. (#108)

## [2.0.0] - 2026-10-28

### Added

- Site scans now retain web-application enumeration failures and collector warning
  details in exported reports, preserve authentication metadata for inaccessible
  applications, keep progress messages in the transcript, and mark unknown storage
  values as partial rather than zero. The warnings of a site collection that differ
  only by the names between quotes (list titles, web URLs) are grouped into one entry
  with the number of similar warnings, in `AssessmentWarnings` and `Reasons`. (#28, #86)
- Pull request template now aligns with contribution guidelines by making
  validation expectations explicit (Pester, ScriptAnalyzer, docs/wiki updates,
  changelog, and Windows PowerShell 5.1 compatibility). (#30)
- The readiness check (`Test-SPSSiteInventoryReadiness.ps1`) now shows one line per check with a
  clear status, grouped by section like the readiness check of SPSUpdate: `[ OK ]`, `[WARN]`,
  `[ERR ]` and `[SKIP]`, then a summary and a verdict that tells the operator whether the scan can
  run (an error blocks it, a warning does not). It also checks that the session is elevated, that
  the settings file loads and that its output folder is usable, that the farm can be reached and
  that the web applications to scan exist, and it compares the settings with the example
  configuration to list the blocking signals and weights that an older settings file does not have.
  The script exits with code 1 when there is an error, accepts `-SkipSharePoint` to check a host
  that is not a farm server, and returns a summary object only with `-PassThru` (it used to return
  a small object of its own by default). The checks are the new public functions
  `Get-SPSReadinessCheck` and `Write-SPSReadinessReport`. When the example configuration
  file is not found, the check now shows a skipped `Comparison with the example` result
  instead of silently leaving the comparison out; the verdict and the exit code do not
  change. (#32, #89)
- Site scans now report IRM-enabled lists (`IrmEnabledListCount`) and site lock
  state (`SiteLockState` / `IsLockedSite`) in CSV/JSON/HTML outputs. The example
  scoring configuration treats both as migration blockers; for locks this was later
  narrowed to `NoAccess` (#65). A `ReadOnly` lock, which SharePoint also reports as
  write-locked, is reported as `ReadOnly` and not as `NoAdditions`. (#38, #82)
- Only a `NoAccess` site lock is a migration blocker in the example configuration now. A
  `NoAccess` lock makes the site unreadable, so the migration tools skip it, while `NoAdditions`
  and `ReadOnly` restrict changes only and are often a deliberate migration freeze. The new
  `HasNoAccessLock` signal replaces `IsLockedSite` in `Scoring.BlockingSignals`; `IsLockedSite` and
  `SiteLockState` still report every lock, and a settings file that lists `IsLockedSite` keeps its
  behavior. The alert follows the state: `NoAccessSite` (`High`) for `NoAccess`, and `LockedSite`
  (`Medium`) for `NoAdditions` and `ReadOnly`. The HTML report gains a card and shows the lock in the details of a site
  collection, and the orchestrator warns when `NoAccess` sites exist and neither signal is listed. (#65)
- Reporting now emits a modular JSON report pack (`-sites-`, `-auth-`,
  `-workflows-`, `-irm-locks-`, `-alerts-`) with a `-manifest-` file while
  preserving the existing CSV/JSON/HTML outputs. The HTML report now includes
  navigation shortcuts and risk indicator cards for key migration blockers. `SizeGB`
  keeps four decimals instead of two, so a farm of small site collections no longer
  reports 0 GB of content. (#51, #84)
- Added SMAT-parity large-content signals with configurable thresholds:
  large sites, large lists, large-list views, checked-out files, and files with
  high version counts. CSV/JSON/HTML outputs now surface these fields and
  examples; report-pack adds `-large-content-*.json`; alerts include dedicated
  large-content entries. The queries that read the checked-out files, the file
  versions, the publishing pages and the HTML files are built with the `SPQuery`
  type of the loaded SharePoint assemblies: a name without a public key token is
  not resolved on a farm server. (#36, #80)
- Added SMAT workflow running-instance parity signals:
  `Workflow2010RunningInstanceCount` and `Workflow2013RunningInstanceCount`,
  including CSV/JSON/HTML/report-pack fields and dedicated alerts, with
  best-effort behavior when Workflow Manager instance APIs are unavailable. (#37)
- Added SMAT P0 site-template parity depth signals:
  explicit template compatibility mapping (`Compatible` / `Unsupported` /
  `Review`), unsupported-template blocker flag (`IsUnsupportedSiteTemplate`),
  and template-language review metadata (`TemplateLanguage*`). These fields are
  now propagated to CSV/JSON/HTML/report-pack and alert outputs, with
  configurable rules under `TemplateParity`. (#39)
- The five classic customization signals, scored since 1.0.0, are now columns of the inventory:
  `EventReceivers` (custom receivers only), `CustomMasterPage`, `SandboxSolutions`,
  `UniquePermissionsCount` and `UsesCustomFarmFeature`. They were only visible in the `Reasons`
  text, and not at all when their weight was 0 or missing, so the CSV could not be filtered on
  them and the HTML report had nothing for them. They are in the CSV and JSON, and in the
  details of a site collection in the HTML report, with a summary card for four of them, and the
  failure rows carry them empty like the other signals.
  Tests keep every signal that the example configuration weights or blocks on a field of the
  record. Their scores and categories are unchanged. (#77)
- Added SMAT apps parity signals: `AppInstanceCount`, `AppWebCount`, and
  `AppInstanceExamples`. These fields are now propagated to scoring, CSV/JSON/HTML
  outputs, report-pack `-apps-*.json`, and dedicated app alerts. (#40)
- Added SMAT page and publishing parity signals: `PublishingInfrastructureEnabled`,
  `PublishingWebCount`, `PublishingPageCount`, `PublishingPageLayoutCount` /
  `PublishingPageLayoutExamples` (Publishing Sites and Publishing Pages scans) and
  `CustomizedPageCount` / `CustomizedPageExamples` (Customized Pages scan: web-root
  pages, System Account edits ignored). They are propagated to scoring, CSV/JSON/HTML
  outputs, report-pack `-publishing-*.json`, and dedicated alerts. Publishing signals
  are weighted but not blocking by default, and the page-layout scan is capped by the
  new `LargeContentThresholds.MaxItemsForPublishingPageScanPerLibrary`. (#42)
- Added SMAT permission and policy parity signals: `CustomPermissionLevelCount` /
  `CustomPermissionLevelExamples` (Custom Permission Level), `EmailEnabledListCount` /
  `EmailEnabledListExamples` (Email Enabled Lists), `HtmlFileCount` / `HtmlFileExamples`
  (Browser File Handling, collected only in Permissive web applications) and, per web
  application, `BrowserFileHandling`, `WebAppPolicyCount` and `WebAppPolicyExamples`
  (Web Application Policies, read by the new `Get-SPSWebApplicationPolicy`). They flow to
  scoring, CSV/JSON/HTML (including a web application policies section), a new
  `-permissions-*.json` report-pack dataset and dedicated alerts. A new `PermissionLevels`
  setting adds localized names of the permission levels SharePoint provisions, and
  `LargeContentThresholds.MaxItemsForHtmlFileScanPerLibrary` caps the HTML file count.
  `Restricted Read`, which the publishing features provision without a base type, is one of
  the built-in names, so a publishing site is not reported as having a custom permission
  level. A failed policy read marks the site records partial instead of reporting no policies.
  (#43, #98)
- Added the subsite readiness analysis. Subsites are supported in SharePoint Online, but modern
  SharePoint favors one site collection per unit of work, connected by hub sites, so a large or
  deep hierarchy is a restructuring topic to plan, never a blocker. Each site gets
  `SubsiteCount` (the webs below the root web, app webs left out), `MaxSubsiteDepth` (the deepest
  level, 1 = directly below the root web) and `SubsiteExamples` (up to five of the deepest
  subsites), in the CSV/JSON/HTML outputs, with a summary card in the HTML report. They are
  weighted lightly in the example configuration (`SubsiteCount = 0.05`, `MaxSubsiteDepth = 0.25`)
  and are not blocking, and a new `Low` alert, `Subsites`, carries the restructuring guidance
  with its Microsoft Learn reference. A web that cannot be placed below its site collection marks
  the site partial. The HTML report calls the number of webs of the site collection, the root web
  included, `Webs` (it was `Sub-webs`). (#33)
- Added SMAT managed metadata parity: `ManagedMetadataListCount`,
  `ManagedMetadataColumnCount`, `ManagedMetadataTermSetCount` and `ManagedMetadataExamples`
  (Managed Metadata Columns). A managed metadata column is a visible `TaxonomyFieldType`
  or `TaxonomyFieldTypeMulti` field, Enterprise Keywords included; term sets are counted
  by ID from the field definitions, without calling the term store service. They flow to
  scoring (weighted, not blocking), CSV/JSON/HTML, a per-list `-managedmetadata-*` CSV/JSON
  report with a matching HTML section, and a dedicated alert, with guidance to migrate
  these lists close to the term store. A column or list property that cannot be read
  marks the site partial instead of reporting no managed metadata or an empty value.
  Hidden lists are skipped, so the newsfeed list that every site has (`MicroFeed`, with its
  hashtags column) is not reported as a use of the term store. (#44, #81)
- Added SMAT BCS and external list parity: `ExternalListCount` / `ExternalListExamples`
  (External List scan: lists backed by a Business Connectivity Services external content
  type, detected through SharePoint's external data source flag) with a per-list
  `-externallists-*` CSV/JSON report that records the LOB system instance, entity namespace
  and entity of each list, and the new `Get-SPSBcsApplication`, which reads the Business
  Data Connectivity metadata store (BCS scan) through the BDC proxy of each web
  application's service application proxy group, without needing a site collection, into a
  `-bcs-*` CSV/JSON report with the LOB system type, instances and entities. Stores are
  identified by their BDC service application ID, not by catalog ID. They flow to scoring, CSV/JSON/HTML (external list and BCS sections), the
  manifest and dedicated alerts (`ExternalLists`, `BcsApplication`, `BcsInventoryPartial`),
  with guidance that BCS is retired in SharePoint Online and that these scenarios need a
  replacement such as Power Apps. The example configuration weights `ExternalListCount` and
  treats it as a migration blocker like InfoPath; the run warns when external lists are
  found and an existing configuration does not list it in `Scoring.BlockingSignals`. Nothing is read from the external
  systems and no connection setting or credential is collected. A list, LOB system, web
  application or metadata store that cannot be read marks the site or the BCS report
  partial, and an external list whose binding cannot be read is still counted. (#41)
- Added an alert remediation catalog. Every risk alert now carries a remediation hint and
  a Microsoft Learn reference taken from one catalog (`Get-SPSAlertCatalog`), so the same
  signal always gives the same severity, explanation and advice. The alerts are written to
  a new `-alerts-*.csv` next to the JSON, listed in the manifest, and the HTML report gains
  an "Alerts and remediation" section that groups them by type with the number of sites or
  web applications concerned. The alert logic moves out of `Export-SPSInventoryReport`
  into `Get-SPSInventoryAlert` with tests that every alert type is cataloged and documented
  in the new [Alerts and remediation](wiki/Alerts.md) wiki page. (#45)
- Added the `SharePointAlerts.IncludeUserLogin` setting (default `$true`) to leave the login
  name of the alert owners out of the SharePoint alerts report. The owners are then not looked
  up at all and `UserLoginName` stays empty. While the names are collected, the scan logs a
  notice saying that the alert files contain personal data. A value that is not `$true` or
  `$false` is rejected when the settings file is loaded, because the string `'false'` would
  otherwise collect the names the operator meant to leave out. (#63)
- Added the SMAT Alerts parity: the SharePoint alerts ("Alert Me" subscriptions) that users
  set up are now inventoried. Each site gets `SharePointAlertCount` (exact, every user, every
  web; informational, not scored by default) and a new `-sharepointalerts-*.csv/json` report
  lists one row per alert: where it applies (web, list or item), its event type, frequency,
  time, status, delivery channel, CAML filter and owner. Migration tools do not migrate
  alerts and SharePoint Online retired SharePoint Alerts from July 2026, so a new `Medium`
  alert, `AlertSubscriptions`, tells the administrator to plan a replacement with SharePoint
  rules or Power Automate. The rows are capped per site by
  `LargeContentThresholds.MaxAlertRowsPerSite` (5000 by default); an unreadable alert or a
  reached cap marks the site partial. The files hold
  the login names of the alert owners, so they stay out of the HTML report. (#45)
- Added the `Workflow2013` alert. SharePoint 2013 workflows were fully retired in SharePoint
  Online on 2 April 2026, so a site that still has some now raises a `High` alert with a
  remediation (rebuild them, for example with Power Automate), like `Workflow2010` does for the
  2010 engine. `Workflow2013Running` moves from `Medium` to `High`, because a running instance
  cannot be restarted in SharePoint Online any more. (#66)
- Added the lab scripts (`tools/lab`, not part of the release package) to test a release on a lab
  SharePoint farm. `Invoke-SPSLabTest.ps1` creates small, labeled site collections that trigger
  known signals (subsites, locks, large content, permissions, alerts, publishing, InfoPath, event
  receivers, custom master page, a blog template and, best effort, workflows, IRM and incoming
  e-mail), writes lab settings from the example configuration of the toolkit being tested with the
  large-content thresholds lowered, runs the inventory, checks the reports against what each
  scenario must produce (PASS, FAIL, INFO or SKIP, with the actual values and the assessment of
  every lab site), and removes the lab, and only the lab, on request. Tests keep the expectations
  in line with the inventory record and the alert catalog. The wiki page "Lab testing" documents
  the scenarios and what stays manual. (#75) The `event-receiver` scenario is skipped when SharePoint
  cannot load the assembly of the receiver (it needs a deployed assembly), the `event-receiver` and
  `custom-master` scenarios read the `EventReceivers` and `CustomMasterPage` columns, the script
  prints a line per site collection while it creates or removes the lab, and it prints the settings
  file and the report folder before the inventory. (#87)
- Zone-aware web application authentication inventory, including mixed Windows/FBA,
  membership/role provider names and explicit identity-review flags. The example
  configuration treats `HasFbaZone` as a SharePoint Online migration blocker.
  Existing configurations remain unchanged and receive a warning when FBA is found
  without that blocking rule.
- Content-type web definitions and list bindings collected during the existing site
  walk, with IDs, parent IDs, field types, document-template references and collection
  completeness. Dedicated `-contenttypes-` CSV/JSON files and authentication/content-type
  HTML sections complement the per-site summary; standard types are not automatically
  classified as custom or blocking. (#26)
- Personal sites (My Sites, template `SPSPERS`) and site masters (hidden site collections
  whose host name is `sitemaster-` followed by a GUID) are now left out of the inventory by
  default: they are not sites to migrate and they buried the other site collections. A new
  optional `Scope` section of the settings, with `IncludePersonalSites` and
  `IncludeSiteMasters` (both `$false` by default, also when the section is missing), brings
  them back; setting both to `$true` restores the scope of 1.x. A site master is skipped
  before it is opened, a personal site as soon as the template of its root web is read, and the
  My Site host (`SPSMSITEHOST`) stays in the scan. The HTML summary, the log and the manifest
  (`Summary.ExcludedPersonalSites` and `Summary.ExcludedSiteMasters`) say how many were left
  out. (#85)

### Changed

- Workflow counts now exclude historical "previous version" workflow associations
  when SharePoint metadata flags them (with a marker-based fallback for English
  and French previous-version names when metadata is unavailable), so migration
  complexity is based on active workflows and does not misclassify qualifiers such
  as `SLA: 48`. The counts can be lower than the ones of 1.1.0. (#31)
- The example configuration weights the new signals and lists more of them in
  `Scoring.BlockingSignals`: `HasFbaZone`, `IrmEnabledListCount`,
  `IsUnsupportedSiteTemplate`, `HasNoAccessLock` and `ExternalListCount`. A configuration
  copied from this release classifies more sites as Blocking than 1.1.0 did. Settings files
  are not rewritten: a file written for 1.x keeps working, the new sections
  (`LargeContentThresholds`, `TemplateParity`, `PermissionLevels`, `SharePointAlerts`, `Scope`)
  fall back to their defaults, and the run warns when it finds one of these blockers and the
  file does not list the signal.
- Personal sites and site masters are no longer inventoried by default, so a run reports fewer
  site collections than 1.x. Set `Scope.IncludePersonalSites` and `Scope.IncludeSiteMasters` to
  `$true` to restore the scope of 1.x. (#85)
- The CSV and JSON exports gain a column for every new signal and for five classic signals that
  were scored since 1.0.0 but never exported (`EventReceivers`, `CustomMasterPage`,
  `SandboxSolutions`, `UniquePermissionsCount` and `UsesCustomFarmFeature`), and the run writes
  more files next to them. Read the files by column name, not by position. The CSV files also put
  a quote in front of text that starts with a formula character (see Security below).
- The readiness check (`Test-SPSSiteInventoryReadiness.ps1`) exits with code 1 when a check
  fails, and returns a summary object only with `-PassThru`: it used to return a small object of
  its own by default, so a script that reads its result must pass `-PassThru`. (#32)
- The HTML report calls the number of webs of a site collection, the root web included, `Webs`
  (it was `Sub-webs`). The new `SubsiteCount` counts the webs below the root web. (#33)
- The HTML report is made to be read, and stays small on a large farm. On the lab farm it was
  1.5 MB for 27 site collections and 242,000 px tall, and about 150 MB would be expected for
  3,000 site collections, because 93 % of it was the content type table and the inventory table
  had 78 columns, which a reader had to scroll across. The inventory table is now right after
  the wave plan (it was the last element of the page) and has one compact row per site
  collection: title and URL, category, score, wave, size, template, last modification, status
  and reasons, worst first. Opening a row shows the context of the site collection, the signals
  it raises with their count and examples (a signal at zero is not listed), its assessment
  warnings and its full reasons, and a search box and a count of the site collections shown sit
  next to the category filters. The content types are summarized (definitions, list bindings,
  site collections) instead of listed, and the managed metadata, external list, BCS, farm
  solution and full-trust site tables show at most 200 rows (`-MaxDetailRow` of
  `ConvertTo-SPSInventoryHtml`), with a line that says where the other rows are. The CSV and JSON
  files are not changed: they keep every column and every row. (#101)

### Security

- The CSV reports now neutralize spreadsheet formulas (CSV injection, CWE-1236). Titles of
  sites, lists, content types and alerts, CAML filters and other text typed by the users of the
  farm reach the CSV files, and a spreadsheet reads a cell that starts with `=`, `+`, `-` or `@`
  (or a tab, a carriage return, a line feed, or the full-width form of `=`, `+`, `-` and `@`) as
  a formula, which could run on the machine of the administrator who opens the file. Every CSV the toolkit writes (the inventory, alerts,
  content types, managed metadata, external lists, SharePoint alerts, BCS and farm solutions
  files) now puts a single quote in front of such a text cell, as OWASP recommends, through one
  shared helper. Numbers, including negative ones, booleans and dates are not touched. The JSON
  files and the HTML report keep the original text. A script that parses a CSV must remove the
  leading quote. (#64)

### Fixed

- The scoring no longer depends on the culture of the server. A signal that is not a whole number,
  above all the size of a site collection (`SizeGB`), was read as 1 on a server whose culture has a
  decimal comma (French, Spanish and others) and as a hundred times more or less on a German one,
  so the size counted for nothing in the score and the category: a 400 GB site collection was
  Simple on a French server and Complex on an English one. A number is now used as it is and a
  text is read with the invariant culture. The reasons (`SizeGB=25.5 (+0.51)`) are also written
  with the invariant culture, so the CSV, JSON and HTML reports read the same on every server.
  Re-run the inventory, or re-score it, on a server whose culture has a decimal comma to get the
  right categories. (#102)

## [1.1.0] - 2026-09-21

### Added

- The self-contained HTML report now includes a **Farm solutions (WSP)** section: a summary box (total solutions, custom, full-trust code, web-app resource) and a table with each solution's Deployed / Custom / full-trust / CAS policy / web-app resource / feature count / scopes, so the WSP analysis (the tool's main differentiator) is visible in the shareable report and not only in the `-solutions-` CSV/JSON. `ConvertTo-SPSInventoryHtml` and `Export-SPSInventoryReport` gain a `-SolutionMap` parameter, wired by the orchestrator.

### Changed

- Custom farm solutions are now **auto-detected**: `Get-SPSFarmSolutionMap` treats a solution as custom unless its name matches a known Microsoft / out-of-the-box marker, so `CustomSolutionPrefix` is no longer required — a typical run needs no per-client configuration. `CustomSolutionPrefix` becomes an optional override, and new `AutoDetectCustom` / `KnownMicrosoftPrefix` parameters (surfaced as `AutoDetectCustomSolutions` / `KnownMicrosoftSolutionPrefix` in the settings) let you tune or disable the behaviour.

### Fixed

- `Get-SPSFarmSolutionMap` now reports `FeatureCount` for solutions that are added but not deployed. Reading each feature's id/scope can throw until a solution is deployed; the count is now captured separately and each feature is read best-effort, so a non-deployed custom WSP still reports how many features it ships (ids/scopes may stay empty until deployment).
- The `EventReceivers` signal now counts only **custom** event receivers (those registered from a non-Microsoft assembly). Out-of-the-box receivers on native lists (Search Center, App Catalog, MySite host, ...) are no longer counted, so stock sites are no longer wrongly promoted to a higher complexity category.

## [1.0.0] - 2026-09-21

### Added

- Migration wave plan: new `Group-SPSMigrationWave` assigns each scored site a `Wave` number and `WaveName` from a configurable `MigrationWaves` category-to-wave mapping (default one wave per category; an organization can instead group several categories into a single wave). The site CSV/JSON gains `Wave`/`WaveName` columns and the HTML report gains a "migration wave plan" section (sites and total content size per wave).
- Deep farm-solution (WSP) analysis: `Get-SPSFarmSolutionMap` now characterizes each solution's migration risk directly from `SPSolution` (no package cracking) — `ContainsGlobalAssembly` (full-trust code), `ContainsCasPolicy`, `ContainsWebApplicationResource`, `DeploymentState`, deployed web-application and server counts, feature count and scopes, plus an `IsFullTrustCode` flag. A new per-site signal `UsesFullTrustCode` flags sites activating a feature from a custom full-trust WSP and is treated as blocking in the example configuration.
- `Export-SPSSolutionReport` — exports the enriched farm-solution map as its own CSV (array columns flattened) and JSON (arrays intact), so the WSP estate is a first-class deliverable next to the site inventory.
- InfoPath detection: `Get-SPSSiteCustomization` now reports `InfoPathFormCount` (InfoPath form libraries and lists whose forms were customized with InfoPath). InfoPath Forms Services is retired and has no SharePoint Online equivalent, so the signal is weighted heavily and treated as blocking in the example configuration; the count is surfaced as a column in the CSV/JSON output.
- Workflow signal split: `Get-SPSSiteCustomization` now reports `Workflow2010Count` (legacy SharePoint 2010 engine, retired in SharePoint Online) and `Workflow2013Count` (Workflow Manager) instead of a single `WorkflowAssociationCount`, and both counts are surfaced as columns in the CSV/JSON output. The example scoring weights 2010 workflows more heavily than 2013.
- `ConvertTo-SPSInventoryHtml` — renders the scored inventory as a single self-contained HTML report (Aptos style, blue `rgb(31, 56, 100)` headings, per-category summary box, sortable/filterable site table). No external resource, no farm call.
- Initial scaffold of the **SPSSiteInventory** toolkit (read-only SharePoint Server site inventory and migration-complexity categorization).
- `SPSSiteInventory.Common` module with the V1 building blocks:
  - `Measure-SPSSiteComplexity` — configurable scoring engine mapping customization signals to a category from 1 (Simple) to 4 (Blocking).
  - `Get-SPSInventorySetting` — loads and validates the `.psd1` settings file.
  - `Get-SPSSiteInventory` — enumerates site collections with identity and volumetry.
  - `Get-SPSSiteCustomization` — collects per-site customization signals.
  - `Get-SPSFarmSolutionMap` — correlates farm solutions (WSP) with the features they deploy.
  - `Export-SPSInventoryReport` — writes the scored inventory to CSV, JSON and a self-contained HTML report.
  - `Import-SPSSharePointCommand`, `Get-SPSInstalledProductVersion`, `Initialize-SPSScript`, `Add-SPSInventoryEvent` — session and logging helpers.
- `Invoke-SPSSiteInventory.ps1` orchestrator and `Test-SPSSiteInventoryReadiness.ps1` prerequisite check.
- `inventory-settings.example.psd1` neutral configuration example (scoring weights, thresholds, blocking signals, custom-solution prefixes).
- Pester tests for the pure scoring, settings, HTML-rendering, solution-report and migration-wave functions, PSScriptAnalyzer settings, and CI workflows (Pester, Release, Wiki).

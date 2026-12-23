# Usage

## Running a scan

```powershell
.\Invoke-SPSSiteInventory.ps1 -ConfigPath .\config\inventory-settings.psd1
```

The orchestrator:

1. starts a transcript and prints a banner;
2. loads the SharePoint commands and your settings;
3. builds the farm-solution map (custom-code detection) and, with `-ExportSolutionPackage` or `-SolutionPackagePath`, inspects the WSP packages and matches them to it;
4. reads configured authentication across all zones, then enumerates site collections (personal sites and site masters are left out unless the `Scope` settings keep them);
5. collects customization signals, content-type definitions and list bindings, and scores each site;
6. exports CSV, JSON and a self-contained HTML report to the configured output folder.

The scan is timed (see [How long a scan takes](#how-long-a-scan-takes)).

Add `-ExportSolutionPackage` to inspect the WSP packages of the farm in the same run: the scan saves them in a temporary folder, reads them and removes the folder as soon as they are read, so that none goes in the reports folder. Add `-SolutionPackagePath <folder>` for packages that you already have (see [Inspecting WSP packages offline](Solution-Packages#from-the-main-scan)). Without either, the scan ends by telling how, when the farm has solutions.

Progress is reported for both site-collection enumeration and per-site assessment.
Collection read failures are recorded as partial or failed assessments and do not
prevent later site collections from being processed. A web application whose site
list cannot be read, or whose lazy enumeration stops early, is represented by a
`WebApplication`-scope failure row; earlier site records are retained. Partial scores
are provisional, because what could not be read counts as 0: a Simple site collection
with a partial assessment is placed in the `Needs review` wave, not in the quick wins,
until it is read in full, and a partial site collection of another category keeps the
wave of its category. Failed site assessments have no category or score and are placed
in the `Not assessed` wave. Review collector warning details, transcript progress and
the report's status fields before planning migration waves.

## How long a scan takes

The scan is timed, as a whole and phase by phase, so that the duration of a large farm can be
estimated from a small one. The log says it:

- one line for each site collection when its signals are collected, with its number, how long it
  took (from the moment it is opened to the moment it is released, without the lines of the log), its assessment status and its
  URL, for example `Site collection 5/34 done in 38 s (Complete): https://intranet/sites/team`. A
  site collection that failed has its line too, and the number counts the rows of a web application
  whose site list could not be read, which are not site collections and have no line;
- when the collection ends, one line with the number of site collections, the average of their
  durations and the three slowest;
- with `WebReport.Enabled`, one line for each site collection when its webs are read, with its number,
  how long it took, its number of webs and its URL, for example
  `Webs of site collection 5/34 read in 0.8 s (12 web(s)): https://intranet/sites/team`, and when the
  pass ends one line with the number of webs, the average time that a web took and the three slowest
  webs. There is no line for each web, which would put thousands of events in the Event Log of a farm
  with many webs: the time of each web is in its row of the web report (`ScanSeconds`);
- one line when each phase ends, such as `Collecting the customization signals: done in 18 min 20 s
  (34 site collection(s)).` The phases are loading the settings and the SharePoint commands, the
  farm-solution map, the inspection of the solution packages (only when they are inspected), the
  enumeration of the site collections, the collection of the signals, the processing of the results
  (the migration waves), the reading of the webs (only when the web report is on), the three
  farm-wide reads (BCS, Secure Store, profile property mappings) and
  the writing of the reports;
- the last line of the log gives the total and the phases: `Scan finished in 19 min 04 s. By phase: ...`.

Durations under 10 seconds keep a decimal (`3.4 s`); longer ones are written as `38 s`,
`2 min 05 s` or `1 h 03 min 12 s`, whatever the language of the server.

The manifest has the same durations as numbers in a `Timing` object:

| Field | Meaning |
| --- | --- |
| `StartedAt` | When the run started (ISO 8601). |
| `ScanSeconds` | Seconds from the start of the run until the first report is written. The time that the reports take is not in it, because the manifest is one of them: the last line of the log has it. |
| `Phase` | One row for each phase that ended before the reports, with its `Name` and its `Seconds`, in the order they ran. |
| `Site` | One row for each site collection, with its `Url`, its `Seconds` and its `AssessmentStatus`, in the order they were read. |

`Timing` is a new field of the manifest, so `ReportPackVersion` stays `1.0`. `Export-SPSInventoryReport`
gives `Timing` the value of its `-Timing` parameter, and `null` without it. The inventory files and the
HTML report do not hold the durations.

## Output files

Each run writes the site inventory in three timestamped formats, a modular JSON
report pack, plus a dedicated farm-solution report, to the output folder:

| File | Purpose |
| --- | --- |
| `*.csv` | Site inventory for review in Excel; one row per site collection. |
| `*.json` | Site inventory for downstream automation (for example feeding migration wave planning). |
| `*.html` | A shareable, self-contained report to read: summary and risk indicators, alerts, migration wave plan, a compact table of the site collections (worst first, one row to open for the details) and the detail sections. A farm with more than 3000 site collections gets an entry page and table pages in the same folder, named after it (`*-sites-<category>-<n>.html`): see [Reading the HTML report](#reading-the-html-report) and the [`Report` section](Configuration#report-section). |
| `*-manifest-*.json` | Report-pack manifest with the layout version (`ReportPackVersion`), generation metadata, top-level counters, the durations of the scan (`Timing`) and file references. |
| `*-sites-*.json` | Site inventory dataset used by the dashboard/report-pack consumers. |
| `*-auth-*.json` | Authentication-by-web-application dataset (zone/provider summary + collection counts). |
| `*-workflows-*.json` | Workflow/template-focused dataset (`Workflow2010Count`, `Workflow2010Examples`, `Workflow2013Count`, running-instance counts, template-compatibility and template-language review fields, status, `NotCollectedSignals`, category). |
| `*-apps-*.json` | App-focused dataset (`AppInstanceCount`, `AppWebCount`, `AppInstanceExamples`, status, category). |
| `*-permissions-*.json` | Permissions and policy dataset (`CustomPermissionLevelCount`/`Examples`, `EmailEnabledListCount`/`Examples`, `HtmlFileCount`/`Examples`, plus the web application values `BrowserFileHandling`, `WebAppPolicyCount`/`Examples` repeated per site collection, status, category). Web application failure rows (`InventoryScope` = `WebApplication`) are included so the policy values read for an application whose site collections could not be enumerated are kept. |
| `*-publishing-*.json` | Publishing and customized-page dataset (`PublishingInfrastructureEnabled`, `PublishingWebCount`, `PublishingPageCount`, `PublishingPageLayoutCount`/`PublishingPageLayoutExamples`, `CustomizedPageCount`/`CustomizedPageExamples`, status, category). |
| `*-irm-locks-*.json` | Security/lock dataset (`IrmEnabledListCount`, `SiteLockState`, `IsLockedSite`, `HasNoAccessLock`). |
| `*-large-content-*.json` | Large-content risk dataset (`IsLargeSite`, large lists/views, checked-out files, high file-version counts, large Excel files, plus examples). |
| `*-collaboration-*.json` | Collaboration dataset (`AudienceTargetedListCount`, `AudienceTargetedItemCount`, `AudienceTargetedExamples`, `SiteNotebookCount`, `SiteNotebookExamples`, `CustomizedProfilePageCount`, `CustomizedProfilePageExamples`, status, category). |
| `*-alerts-*.csv` / `*-alerts-*.json` | Normalized risk alerts extracted from the site signals, each with its severity, an explanation and a remediation hint (and the Microsoft Learn page behind it). The `SharePointOnPrem` mode has its own severity and words for them. One alert per site collection and signal; web application and BCS alerts are written once per web application and per LOB system. The CSV is for Excel, the JSON for automation. The alert types and their advice are listed in [Alerts and remediation](Alerts). |
| `*-solutions-*.csv` | Farm-solution (WSP) inventory for Excel; one row per solution, with the feature scopes/ids flattened. |
| `*-solutions-*.json` | Farm-solution (WSP) inventory for automation, with the feature scopes/ids kept as arrays and the details of the features (id, name, title, scope) kept as objects. |
| `*-solution-packages-*.csv` / `*-solution-packages-*.json` | Only when packages were inspected (`-ExportSolutionPackage` or `-SolutionPackagePath`). The WSP packages that were inspected, one row per package: whether it is custom, its full-trust code, the number of assemblies and features, the .NET framework, the farm solution it matches and what differs. The same file as `Export-SPSSolutionPackageReport` writes (see [Inspecting WSP packages offline](Solution-Packages#the-files)). |
| `*-solution-assemblies-*.csv` | Only when packages were inspected. One row per assembly of the inspected packages, with its strong name, public key token, framework and where it is deployed. |
| `*-eventreceivers-*.csv` / `*-eventreceivers-*.json` | The custom event receivers that `EventReceivers` counts, and those that the settings ignore, by site collection. One row per assembly and class: the assembly as it is registered and split (`AssemblyName`, `AssemblyVersion`, `PublicKeyToken`), the class, the number of receivers (`ReceiverCount`) and of lists (`ListCount`), the event types, the first list where the class is registered, and the solution that ships the assembly. `SolutionMatch` is `NotChecked` when no package was inspected, `None` when no inspected package ships the assembly (a package that could not be read in full may be the one that does), and `AssemblyNameAndKey` or `AssemblyName` when one does, with `PackageName` and `FarmSolutionName` (empty when the package is not deployed in the farm). The match is on the name of the assembly and, when both have one, its public key token: the version is not compared. `Ignored` is `True` on the rows of an assembly that the settings ignore (`EventReceivers.IgnoreAssemblies`, see [Configuration](Configuration#eventreceivers-section)): those receivers are listed here and are not in `EventReceivers`. At most 200 assemblies and classes are kept for a site collection (the first 200 that the scan meets), and `EventReceivers` stays exact when some are left out (a warning says so). |
| `*-workflow-associations-*.csv` / `*-workflow-associations-*.json` | The classic (SharePoint 2010) workflow associations that `Workflow2010Count` and `Workflow2010RunningInstanceCount` count, by site collection. One row per association of a web, a list or a library: the site collection (`SiteUrl`), the web (`WebUrl`), `Scope` (`Web` or `List`), the list or library (`ListTitle` and `ListUrl`, empty for a web), the name of the workflow (`WorkflowName`), `Counted` and `RunningInstances`. `Counted` is true when the association is in `Workflow2010Count`. A previous version of a workflow, which SharePoint keeps as an association of its own, is not counted, but its running instances are in `Workflow2010RunningInstanceCount`: so the counted rows of a site collection add up to its `Workflow2010Count`, and all its rows to its `Workflow2010RunningInstanceCount`. The rows of the previous versions stop at 1000 for a site collection (the counts stay exact, and a warning says so). |
| `*-custom-farm-features-*.csv` / `*-custom-farm-features-*.json` | The features of the custom farm solutions that the site collections activate, which `UsesCustomFarmFeature` and `UsesFullTrustCode` stand for, by site collection. One row per feature and scope: the site collection (`SiteUrl`), the feature (`FeatureId`, `FeatureName`, which is the folder of the feature, and `FeatureTitle`, as SharePoint gives it, or the one of the inspected package when the farm gives none), `Scope` (`Site` for a feature of the site collection, `Web` for a feature of its webs), the farm solution that ships it (`SolutionName`), `IsFullTrust` (that solution is full-trust code), `ActivationCount` (1 for a feature of the site collection, the number of webs that activate it for a feature of Web scope) and `FirstWebUrl` (the first of those webs). A feature of Web scope is one row whatever the number of webs, so the files have a row for each feature that a site collection activates and not for each web. Group the rows by `SolutionName`, or by `FeatureId`, to group the site collections by the kind of space they are. |
| `*-webs-*.csv` / `*-webs-*.json` | Only when the web report is on (`WebReport.Enabled` in the settings; see [Configuration](Configuration#webreport-section)). The webs of the site collections, for a migration that gives every subsite a site of its own: one row for each web, the root web included, so a site collection has as many rows as its `SubWebCount`. A site collection whose webs cannot be listed, such as one that is locked with NoAccess (its `SubWebCount` is empty), has one row, for its root web, so that it is not taken for a site collection without webs: `WebUrl` is its URL, `Depth` is 0, `WebInventoryComplete` is `False`, `WebInventoryWarnings` gives the reason and everything else is empty, and the webs below it are not in the report. The site collection (`SiteUrl`) and the web (`WebUrl` and `Title`); `RelativeUrl`, the part of its URL that is below the root web (empty for the root web, for example `hr/payroll` for another); `Depth` (0 for the root web, 1 for a web directly below it, and so on) and `ParentWebUrl` (the URL of the web that it is in, empty for the root web); `IsAppWeb` (an app web has no `RelativeUrl`, no `Depth` and no `ParentWebUrl`, because its URL is not below the site collection, and `SubsiteCount` leaves it out); `Template` (the template and the configuration, such as `STS#0`), `TemplateLanguageLcid` and `TemplateLanguageTag`; `HasUniquePermissions` (the web does not inherit its permissions; the root web never does); `LastModified` (the date of the last item changed in the web, as `yyyy-MM-dd HH:mm:ss`); `ListCount` and `LibraryCount` (the lists, and the document libraries, that are not hidden); `CustomFarmFeatureCount`, `CustomFarmFeatureSolutions` and `CustomFarmFeatureNames` (the features of the custom farm solutions that the web activates, with their title and their solution; the features of the site collection itself are in its record); `ScanSeconds` (the time that it took to read the web); and `WebInventoryComplete` and `WebInventoryWarnings`. A value that could not be read is empty, and `null` in the JSON file, and `WebInventoryComplete` is `False`, so that it is never taken for 0, `False` or an empty text. The manifest lists the files (`Files.WebsCsv` and `Files.WebsJson`) and has the number of rows as `Summary.WebCount`, which is `null` when the report is off, and the log warns for a site collection whose rows do not match its `SubWebCount`. The size of a web is not reported. |
| `*-contenttypes-*.csv` / `*-contenttypes-*.json` | Content-type definitions and list bindings, including standard types. One row per web definition or list binding, not per item. |
| `*-managedmetadata-*.csv` / `*-managedmetadata-*.json` | Managed metadata columns by list, following the SMAT Managed Metadata Columns report. One row per list or library with at least one visible managed metadata column. |
| `*-externallists-*.csv` / `*-externallists-*.json` | External lists by list, following the SMAT External List report. One row per list backed by a Business Connectivity Services (BCS) external content type, with its BCS binding. |
| `*-bcs-*.csv` / `*-bcs-*.json` | BCS LOB systems of the farm, following the SMAT BCS report. One row per LOB system, with its type, instances and entities. |
| `*-securestore-*.csv` / `*-securestore-*.json` | Secure Store target applications of the farm, following the SMAT Secure Store report. One row per target application, with its name, display name, contact e-mail address, type, credential management URL and ticket time-out. The contact e-mail address is personal data, so it is not part of the HTML report. |
| `*-profilemappings-*.csv` / `*-profilemappings-*.json` | Profile property mappings of the User Profile service applications, following the SMAT Custom Profile Property Mappings report. One row per mapping, with its connection, property, attribute, direction, length and number of profiles, and whether SharePoint Online fills the property. |
| `*-sharepointalerts-*.csv` / `*-sharepointalerts-*.json` | SharePoint alerts ("Alert Me" subscriptions) by alert, following the SMAT Alerts report. One row per alert, with where it applies, what triggers it, how often it is sent and who owns it. Not the risk alerts of `*-alerts-*`. They contain the login names of the owners, unless `SharePointAlerts.IncludeUserLogin` is `$false`, so they are not part of the HTML report. |

### Signals that were not collected

A signal that the operator skipped (`Collectors.Exclude`, or `LightScan.Exclude` for a large site collection)
is not at 0: nobody looked. Its count and its
examples are empty in the CSV and JSON files, `NotCollectedSignals` names it (in the inventory and in the
`*-permissions-*`, `*-large-content-*`, `*-collaboration-*` and `*-workflows-*` files, which hold the signals that
can be not collected), the HTML report shows "Not collected" for it in the detail of the
site collection and says in its summary box how many site collections did not collect it, and the reasons of
the score say `not collected: <signal> (not scored)` when it has a weight or is blocking. The assessment is
not `Partial` because of it. Without `Collectors.Exclude` and `LightScan`, and when Workflow Manager can be
read (see below), `NotCollectedSignals` is empty everywhere.

### Workflow Manager that cannot be read

The SharePoint 2013 workflows run on Workflow Manager, and `Workflow2013Count` and
`Workflow2013RunningInstanceCount` are read from it. When Workflow Manager is not connected to the web
application of a site collection (a farm that has none, or a web application that is not registered with it), or
cannot be reached, nobody can count them, and a 0 would say that none was found. So the two signals are not
collected there, as for a skipped collector (see above): they are empty in the CSV and JSON files, named in
`NotCollectedSignals`, shown as "Not collected" in the detail of the site collection, and the reasons of the score
say `not collected: <signal> (not scored)` when they have a weight. A 0 in these columns always means that none
was found.

- A Workflow Manager that is **not connected** (SharePoint says so: `IsConnected` is false) is a setting of the farm,
  not an error: the assessment is not `Partial` because of it, so that the category and the wave of the site
  collections of a farm that has none do not change, and neither does the score.
- A Workflow Manager that **cannot be checked or read** (SharePoint cannot create the manager or tell whether it is
  connected, it cannot be reached, access is denied, or the site collection refuses the call, as one that is locked
  read-only does) makes the site collection `Partial`, with a warning that gives the reason: nobody knows then whether
  it is connected, so it is not taken for a farm that has none. The counts of the webs that were read before are not
  kept, because a partial sum given as a count would be a lower bound that nobody says is one. Once a web cannot be
  read, the other webs of the site collection are not asked, because the answer would be the same.
- `Workflow2013RunningInstanceCount` alone is not collected when the instance API is not available (Workflow Manager is
  connected and its subscriptions are read), and `Workflow2013Count` is kept. The assessment is not `Partial` because
  of it.

The log warns once for each web application whose Workflow Manager is not connected, and names the first site
collection where it was seen; a read that failed on a site collection has its own warning. The HTML report says in
its summary box how many site collections could not read it, whatever the reason, and what to do: connect the web
application to Workflow Manager, or repair the connection, and run the inventory again. A site collection that read
the workflows but not their running instances has a box of its own, because the connection is not its remedy: its
instance API is not available. The manifest has `Summary.WorkflowManagerUnreadSiteCount` (0 when there are none),
which counts the first and not the second. These signals are not in `Collectors.Exclude`: the operator does not skip
them, and what they need is the connection, or the instance API, not a setting.

### Site collections read with the light profile

When the `LightScan` section of the settings is on (see [Configuration](Configuration#lightscan-section)), a site
collection whose size reaches `AboveSizeGB` is read without the collectors of `LightScan.Exclude`. `ScanProfile`
says `Light` for it and `Full` for the others, and the signals that were skipped are not collected (see above):
they are empty, and `NotCollectedSignals` names them. The HTML report says in its summary box how many site
collections were read this way, the content that they hold and its share of the inventory, and has a "Scan
profile" row in the detail of each of them. The manifest has `Summary.LightScanSiteCount` (0 when there are
none), and the log gives the same count before the scan starts. Without the section, `ScanProfile` is `Full` for
every site collection that was read.

### Site collections left out of the inventory

Personal sites and site masters are left out by default (see the `Scope` section of
[Configuration](Configuration#scope-section)). They get no record in any file. The inventory
says how many were left out:

- the HTML summary box shows a line such as "109 personal site(s) and 10 site master(s) were
  left out of this inventory (Scope in the settings)", only when something was left out;
- the manifest has `Summary.ExcludedPersonalSites` and `Summary.ExcludedSiteMasters`, two
  integers that are always present (0 when nothing was left out or when both kinds are
  included);
- the log of the scan has an `Information` line with the same counts and the settings to change.

`Summary.SiteCollections` counts the site collections of the report, so it does not include
the ones that were left out. The new manifest fields are additive: `ReportPackVersion` stays `1.0`.

### CSV files and spreadsheet formulas

The CSV files are meant to be opened in a spreadsheet, and text typed by the users of the farm
reaches them: titles of sites, lists, content types and alerts, CAML filters, and so on. A
spreadsheet reads a cell that starts with `=`, `+`, `-` or `@`, or with a tab, a carriage return
or a line feed, as a formula, and some locales read the full-width forms of `=`, `+`, `-` and
`@` the same way. A user could therefore craft a title, such as a `HYPERLINK` or a DDE formula,
that runs on the machine of the administrator who opens the file (CSV injection).

Every CSV the toolkit writes therefore puts a single quote in front of a text cell that starts
with one of those characters, as the [OWASP guidance](https://community.owasp.org/attacks/CSV_Injection)
recommends: the spreadsheet reads the cell as text and shows it after the quote. For example, the
title `=HYPERLINK("http://example.test","x")` is written as `'=HYPERLINK("http://example.test","x")`.

- Only text cells change. Numbers (a negative number included), booleans and dates are left alone,
  so a spreadsheet still reads a number as a number. A text cell is always checked, even when it
  looks like a number, because text typed by a user cannot be told from a number.
- The JSON files keep the original text, and so does the HTML report, which encodes it. Read the
  JSON when a script needs the exact values.
- A script that parses a CSV file must remove that leading quote.
- The header row is not changed.

OWASP states that no CSV sanitization is safe for every spreadsheet. Two things to know:

- **Do not save these files as CSV again.** Excel can drop the quote when a file is saved as CSV
  and opened again, which would turn such a cell back into a formula. Treat the CSV files as
  reports to read, and use the JSON files as the data.
- Export-Csv writes every field between double quotes and doubles the quotes inside the text, so
  a comma or a quote typed by a user stays inside its cell when the spreadsheet reads the file as
  the comma-separated CSV it is (for example with Data > From Text/CSV in Excel).

The HTML report also includes configured authentication by web application/zone,
an alerts section that groups the alerts by type with what to do about each, a content-type
summary, a managed metadata section, an external list section, a BCS application section,
a Secure Store section and a profile property mapping section. Authentication errors stop the scan rather than silently
producing Windows-only results. Unrecognized/federated providers are flagged for identity
review; a missing provider identity leaves `HasFbaZone` unknown unless FBA was positively
detected in another provider or zone.

## Output fields

CSV/JSON rows describe site collections and any web-application enumeration failures:

| Field | Description |
| --- | --- |
| `Url` | Site collection URL |
| `Title` | Root web title |
| `WebApp` | Web application name |
| `WebAppUrl` | Web application URL, used to distinguish applications with the same display name |
| `AuthenticationModes` / `AuthenticationZones` | Configured modes and zone/provider summary across every IIS zone, including mixed Windows/FBA |
| `FbaMembershipProviders` / `FbaRoleProviders` | Configured FBA provider names; no credentials or membership data |
| `HasFbaZone` | FBA is configured on at least one zone of the web application; not a measurement of user activity |
| `AuthenticationReviewRequired` | A federated/custom or unidentified provider requires identity review |
| `ContentDb` | Content database name |
| `Template` | Root web template (e.g. `STS#3`, `SITEPAGEPUBLISHING#0`) |
| `TemplateCompatibility` / `TemplateCompatibilityReason` | Baseline SPO template mapping result: `Compatible`, `Unsupported`, or `Review`, with the rule that triggered it. `NotCollected` when the template could not be read (the root web raised an error, as that of a `NoAccess` lock does): `Template` is then empty and the site collection is partial |
| `IsUnsupportedSiteTemplate` | Template is explicitly mapped as unsupported for direct SPO migration |
| `TemplateLanguageLcid` / `TemplateLanguageTag` / `TemplateLanguageName` | Root-web language metadata used for template-language parity checks. Empty when the language could not be read |
| `TemplateLanguageReviewRequired` / `TemplateLanguageReason` | Language metadata is unrecognized or outside configured allow-list and needs review. Empty (not `False`) when the language could not be read: that is not a language to review, the site collection is partial and its warnings say what could not be read |
| `SizeGB` | Storage used, in GB, to four decimals (about 100 KB), so that small site collections are not all 0 |
| `SubWebCount` | Number of webs in the site collection, the root web included |
| `SubsiteCount` / `MaxSubsiteDepth` / `SubsiteExamples` | Webs below the root web (app webs left out), the deepest level of that hierarchy (1 = directly below the root web) and up to five of the deepest subsites as `path (level n)`. SharePoint Online supports subsites, but modern SharePoint favors flat site collections connected by hub sites: weighted lightly, never blocking |
| `LastModified` | Last item modified date (dormancy signal) |
| `InventoryScope` | `SiteCollection` for site rows or `WebApplication` for enumeration failure rows |
| `SiteInventoryComplete` / `SiteInventoryWarnings` | Whether identity, size and root-web metadata were collected; warning text describes missing data |
| `CustomizationInventoryComplete` | False means one or more customization signals may be missing |
| `LowerBoundSignals` | The signals, as column names separated by `; `, whose count is a lower bound because a scan reached the cap of its `LargeContentThresholds` setting (`CheckedOutFileCount`, `FileVersionCount`, `PublishingPageLayoutCount`, `ScriptWebPartCount`, `HtmlFileCount`, `LargeExcelFileCount`, `AudienceTargetedListCount`, `AudienceTargetedItemCount` and `SiteNotebookCount`), or empty. The site collection is not `Partial` because of it and keeps its category and its wave, a warning says where the scan stopped, and the HTML report shows these counts as "at least". A scan that cannot read still makes the site collection `Partial` |
| `NotCollectedSignals` | The signals, as column names separated by `; `, that were not collected because the operator skipped their collector (`Collectors.Exclude`, see [Configuration](Configuration#collectors-section)), or because Workflow Manager could not be read (`Workflow2013Count` and `Workflow2013RunningInstanceCount`, see [Workflow Manager that cannot be read](#workflow-manager-that-cannot-be-read)), or empty. The count and the examples of such a signal are empty, not 0 (see [Signals that were not collected](#signals-that-were-not-collected)). |
| `ScanProfile` | `Full` or `Light`: `Light` when the site collection was read without the collectors of `LightScan.Exclude` because its size reached `LightScan.AboveSizeGB` (see [Configuration](Configuration#lightscan-section) and [Site collections read with the light profile](#site-collections-read-with-the-light-profile)), `Full` for the other site collections, and empty for a row that was not read as a site collection (a web application that could not be enumerated, a site collection that could not be opened). The signals that the light profile skipped are named in `NotCollectedSignals` |
| `Workflow2010Count` | Active SharePoint 2010 workflow associations (legacy engine, retired in SPO); historical "previous version" associations are excluded when detectable |
| `Workflow2013Count` | SharePoint 2013 workflow subscriptions (Workflow Manager). Empty, and not 0, when Workflow Manager is not connected or cannot be read (see [Workflow Manager that cannot be read](#workflow-manager-that-cannot-be-read)): a 0 means that none was found |
| `Workflow2010RunningInstanceCount` | Active SharePoint 2010 workflow runtime instances where counters are exposed, with those of the previous versions of a workflow, which can still run |
| `Workflow2010Examples` | Up to five of the associations behind `Workflow2010Count` and `Workflow2010RunningInstanceCount`, the counted ones with the most running instances first, for example `Approval (list Documents, https://intranet/sites/team): 12 running instance(s)`; a previous version says `[previous version]`. The `*-workflow-associations-*` files give every association, by site collection. |
| `Workflow2013RunningInstanceCount` | Active SharePoint 2013 workflow runtime instances where instance APIs are available. Empty, and not 0, where they are not, or when Workflow Manager cannot be read |
| `AppInstanceCount` / `AppInstanceExamples` | SharePoint add-in instances detected across the site collection and up to five examples (name + web URL) |
| `AppWebCount` | Number of webs identified as app webs (`APP#*` / `IsAppWeb`) |
| `PublishingInfrastructureEnabled` | The SharePoint Server Publishing Infrastructure site collection feature is active |
| `PublishingWebCount` | Number of webs where the SharePoint Server Publishing feature is active |
| `PublishingPageCount` | Items in the Pages libraries of publishing webs |
| `PublishingPageLayoutCount` / `PublishingPageLayoutExamples` | Distinct page layouts, identified by path, used by the scanned pages (lower bound when the scan cap is reached) and up to five examples, shown as the path below the Master Page Gallery with their page counts |
| `CustomPermissionLevelCount` / `CustomPermissionLevelExamples` | Distinct custom permission levels in the site collection and up to five examples with the web that defines them. Provisioned levels are recognized by type and by name (`PermissionLevels.BuiltInNames`) |
| `EmailEnabledListCount` / `EmailEnabledListExamples` | Lists with incoming e-mail enabled and up to five examples (title and list URL) |
| `HtmlFileCount` / `HtmlFileExamples` | `.htm`/`.html` files in document libraries and up to five examples. Collected only when the web application is Permissive, otherwise 0 |
| `ManagedMetadataListCount` / `ManagedMetadataColumnCount` | Lists with at least one visible managed metadata column, and those columns counted once per list. Enterprise Keywords is included; hidden columns and hidden lists (the newsfeed list of every site) are not |
| `ManagedMetadataTermSetCount` / `ManagedMetadataExamples` | Distinct term sets, by ID, that those columns use in the site collection, and up to five lists with their column names |
| `ExternalListCount` / `ExternalListExamples` | Lists backed by a BCS external content type (not migrated) and up to five examples with their entity |
| `SharePointAlertCount` | SharePoint alerts ("Alert Me" subscriptions) of every user, in every web of the site collection. Migration tools do not migrate them and SharePoint Online retired them from July 2026. Exact even when the rows are capped |
| `BrowserFileHandling` | Web application setting, `Strict` or `Permissive`. SharePoint Online enforces Strict |
| `WebAppPolicyCount` / `WebAppPolicyExamples` | Web application policies (all zones and each zone), including accounts SharePoint adds itself, and the first ten as `user: permission levels`. They are not migrated |
| `CustomizedPageCount` / `CustomizedPageExamples` | Customized (unghosted) pages at the root of each web, ignoring System Account edits, and up to five server-relative URLs. List view and form pages are not scanned |
| `InfoPathFormCount` | InfoPath-driven lists/libraries (retired, no SPO equivalent) |
| `IrmEnabledListCount` | Number of lists/libraries with IRM enabled |
| `IsLargeSite` | Site is above the configured large-site threshold |
| `LargeListCount` / `LargeListExamples` | Number of large lists and up to five list examples with item counts |
| `LargeListViewCount` / `LargeListViewExamples` | Number of large-list views and up to five list/view examples with row limits |
| `CheckedOutFileCount` / `CheckedOutFileExamples` | Number of checked-out files and up to five impacted libraries. At most `MaxItemsForCheckedOutFileScanPerLibrary` files are read in each library: a library above it leaves the count a lower bound (`LowerBoundSignals`) and its example says `at least` |
| `FileVersionCount` / `FileVersionExamples` | Number of files above the configured file-version threshold and up to five examples |
| `LargeExcelFileCount` / `LargeExcelFileExamples` | Excel workbooks (`.xlsx`) in document libraries of at least `LargeContentThresholds.LargeExcelFileSizeMB` (10 MB by default) and up to five of them with their size. SharePoint Online does not open a workbook above 10 MB in the browser: it asks the user to open it in Excel. The workbooks are migrated, so the signal says whom to warn. System catalogs are skipped, and at most `MaxItemsForExcelFileScanPerLibrary` workbooks are checked in each library (2000 by default) |
| `AudienceTargetedListCount` / `AudienceTargetedItemCount` / `AudienceTargetedExamples` | List items that target an audience (the Target Audiences column is not empty), the lists that hold them, and up to five of those lists with the number of items and the audiences, for example `/sites/team/Lists/Announcements (3 item(s): Sales, Marketing)`. An audience of the User Profile service is shown by its name, or by its ID when it cannot be resolved. The audience data does not migrate: the items are shown to every reader afterwards. Hidden lists and the system catalogs are skipped, and at most `LargeContentThresholds.MaxItemsForAudienceTargetingScanPerList` items are read in each list |
| `SiteNotebookCount` / `SiteNotebookExamples` | Site notebooks (the OneNote notebooks of the Site Assets library whose name ends in `Notebook`) and up to five of them. The notebook is migrated under another name, so the links to it break. A notebook with no section is listed too, which SMAT leaves out. At most `LargeContentThresholds.MaxItemsForNotebookScanPerLibrary` folders of the library are read |
| `CustomizedProfilePageCount` / `CustomizedProfilePageExamples` | 1 when the site collection is a My Site host and its profile page, `Person.aspx` at the root of its root web, is customized (unghosted), and the page. SharePoint Online has a profile experience of its own, which cannot be customized, so the customization does not migrate. The page is also counted in `CustomizedPageCount`; a file last modified by the System Account is ignored. A change that does not customize the page, such as web parts that a browser adds or moves, is not seen |
| `SiteLockState` / `IsLockedSite` / `HasNoAccessLock` | Site collection lock state (`Unlock`, `ReadOnly`, `NoAdditions`, `NoAccess`, `Unknown`), whether the site has any lock, and whether the lock is `NoAccess`, the only one that makes the site unreadable (and blocking in the example configuration). SharePoint refuses to read a `NoAccess` site collection at all, even its lock flags, so the lock is recognized from that error and the site collection stays `Partial`. `Unknown` means that the flags could not be read for another reason, and comes with a warning |
| `UsesFullTrustCode` | Site activates a feature from a custom full-trust WSP (GAC assembly) |
| `UsesCustomFarmFeature` | Site activates a feature from a custom farm solution (WSP), as identified by the farm-solution map |
| `CustomFarmFeatureCount` | The features of custom farm solutions that the site collection activates, on the site collection or on its webs, each counted once whatever the number of webs that activate it (0 when it activates none; a lower bound when `CustomizationInventoryComplete` is false). It does not change the score: `UsesCustomFarmFeature` does |
| `CustomFarmFeatureSolutions` | The farm solutions that ship those features, separated by `; `: what to group the site collections by to see the kind of space they are |
| `CustomFarmFeatureExamples` | Up to five of those features, the ones that most webs activate first, with the scope, the number of webs for a feature of Web scope and the farm solution, for example `Contoso home page (Web scope, 12 web(s), solution contoso.intranet.wsp)`. The `*-custom-farm-features-*` files give all of them. The title is the one that SharePoint gives, or the one of the inspected package when the farm gives none, and the name of the feature when there is none |
| `SandboxSolutions` | Sandbox (user) solutions in the solution gallery of the site collection, activated or not |
| `CustomMasterPage` | At least one web of the site collection uses a master page other than the ones that SharePoint provisions in the master page gallery (`seattle.master`, `oslo.master`, `v4.master` and, for the My Site templates, `mysite15.master`) |
| `AlternateCssUrlCount` / `AlternateCssUrlExamples` | Webs that set an alternate CSS URL, and up to five as `web URL (CSS URL)`. Modern pages do not use it: the branding is redone, with a site theme for example |
| `XsltListViewCount` / `XsltListViewExamples` | List views that render with XSLT (an `XslLink` that is not a style sheet that SharePoint ships, such as `main.xsl` or `blog.xsl`, or an `Xsl` of their own; personal views, hidden views and the views of hidden lists are not counted) and up to five as `list/view`. The modern list ignores XSLT, so SharePoint shows such a list in the classic experience |
| `ScriptWebPartCount` / `ScriptWebPartExamples` | Script Editor web parts, and Content Editor web parts that embed a `<script>` tag or link to a file, on the home page of each web and on the pages of its Site Pages and Pages libraries, and up to five as `page URL (Script Editor)` or `page URL (Content Editor)`. They do not exist on a modern page. At most `MaxItemsForWebPartScanPerLibrary` pages of a library are read (200 by default); the web parts of list view and form pages are not read |
| `ClassicExperienceOptOutCount` / `ClassicExperienceOptOutExamples` | The site collection and the webs that opted out of the modern list and library experience (the feature `E3540C7D-6BEA-403C-A224-1A12EAFEE4C4` of the site collection and the feature `52E14B6F-B1BB-4969-B89B-C4FAA56745EF` of a web, one each), and up to five as `URL (site collection)` or `URL (web)` |
| `ClassicExperienceListCount` / `ClassicExperienceListExamples` | Lists, hidden ones left out, whose "List experience" setting is classic (`ListExperienceOptions`), and up to five as `title (list URL)`. It is 0 on a SharePoint that has no such setting, such as SharePoint Server 2016 |
| `ModernBlockerCount` / `ModernBlockers` | The kinds of blocker of the modern experience that the site collection has, out of seven (custom master page, alternate CSS URL, publishing features, XSLT list views, script web parts, opt-out of the modern list experience, lists forced to classic), and one text that says how many webs, views, web parts or lists are behind each (`Script web parts (at least 3)` when the web part scan reached its cap, see `LowerBoundSignals`). Not weighed in the example configurations: each blocker weighs through its own signal |
| `EventReceivers` | Event receivers registered on lists from a custom (non-Microsoft) assembly; out-of-the-box receivers are not counted, and neither are those of an assembly that the settings ignore (`EventReceivers.IgnoreAssemblies`, see `IgnoredEventReceivers`). SharePoint registers one receiver per event type and per list, so a class that listens to six events on a hundred lists counts 600. Only the receivers of lists and libraries are read, not those of webs, site collections or content types |
| `IgnoredEventReceivers` | Event receivers registered from a custom assembly that the settings ignore (`EventReceivers.IgnoreAssemblies`, for example an antivirus or a backup agent, see [Configuration](Configuration#eventreceivers-section)). They are not in `EventReceivers`, in the score or in `EventReceiverExamples`, and they are in the `*-eventreceivers-*` files with `Ignored` set to `True`. 0 when no assembly is ignored, and empty for a site collection that could not be assessed |
| `EventReceiverExamples` | Up to five of the assemblies and classes behind `EventReceivers`, the largest first, with the number of receivers and of lists and the first list, for example `Contoso.Intranet / Contoso.Intranet.ItemReceiver: 600 receiver(s) on 100 list(s), first /sites/team/Lists/Tasks (solution contoso.intranet.wsp)`. The solution is named when an inspected package ships the assembly (see `-ExportSolutionPackage` and `-SolutionPackagePath`). The `*-eventreceivers-*` files give the assemblies and classes, up to 200 for a site collection: when it has more, the files and the examples hold the first 200 that the scan meets, and the receivers of the others are only in `EventReceivers`. |
| `UniquePermissionsCount` | Role assignments on the webs that do not inherit their permissions. The root web always has its own, so the value is never 0: it is not a count of webs with unique permissions |
| `ContentTypeCount` | Distinct content-type IDs seen in web definition collections, deduplicated within this site collection |
| `ListContentTypeBindingCount` | Number of content-type bindings across the collection's lists, not the number of distinct designs |
| `ContentTypeInventoryComplete` | False means partial collection: review warnings before interpreting counts or missing definitions |
| `AssessmentStatus` | `Complete`, `Partial` (score may omit unreadable inputs; a Simple site collection that is partial is in the `Needs review` wave), or `Failed` (not scored) |
| `AssessmentWarnings` | Collection/assessment failures associated with this record; also shown in the HTML report. Warnings of the same kind in one site collection, which differ only by the names between quotes of their subject (list titles, web URLs), are written once: the first one in full followed by ` [+N similar]`, where N is the number of other occurrences. Warnings that differ by anything else (the reason, a number) stay separate. The same grouped text appears in `Reasons`; the assessment status does not change |
| `Category` | Complexity category 1–4 |
| `CategoryName` | Simple / Moderate / Complex / Blocking |
| `Wave` | Proposed migration wave number (from the category-to-wave mapping); 0 for a site collection that is in no wave (see `WaveName`) |
| `WaveName` | Proposed migration wave name, or `Needs review` (a Simple site collection whose assessment is partial), `Not assessed` (a failed assessment) or `Unassigned` (a category that no wave takes) |
| `Score` | Numeric complexity score |
| `Reasons` | Human-readable drivers of the score |

## Farm-solution report fields

Each row in the `*-solutions-*` CSV/JSON describes one farm solution (WSP):

| Field | Description |
| --- | --- |
| `SolutionName` | Solution (WSP) name |
| `SolutionId` | Solution GUID |
| `Deployed` / `DeploymentState` | Whether and how the solution is deployed |
| `IsCustom` | Auto-detected as custom (any solution that is not a known Microsoft / OOTB one); can be forced via `CustomSolutionPrefix` |
| `ContainsGlobalAssembly` | Deploys an assembly to the GAC (full-trust code) |
| `ContainsCasPolicy` | Ships a Code Access Security policy |
| `ContainsWebApplicationResource` | Deploys web-application-scoped resources |
| `IsFullTrustCode` | Custom **and** deploys a global assembly (SPO blocker) |
| `DeployedWebApplicationCount` / `DeployedServerCount` | Deployment reach |
| `FeatureCount` / `FeatureScopes` / `FeatureIds` | The features that the farm has registered for the solution, counted once by id (none until the solution is deployed) |
| `FeatureDetails` | JSON only. For each of those features, its `Id`, its `Name` (the folder of the feature), its `Title` (as SharePoint gives it for the UI culture of the session, empty when it cannot be read) and its `Scope`. The reports of the site collections use them to name the feature that a site collection activates (see `*-custom-farm-features-*`) |

The farm only gives booleans and, for a solution that is not deployed, no feature. To read the package itself (strong names and public key tokens of its assemblies, the features and scopes, the framework it was built for), with no farm, see [Inspecting WSP packages (offline)](Solution-Packages).

## Reading the results

### Reading the HTML report

The HTML report is made to be read. The CSV and JSON files keep every column and every row.

A farm with up to 3000 site collections (the `Report.HtmlSplitThreshold` setting) gets **one file**. A
larger one gets an **entry page**, which is the file named like the other reports, and **table pages** in
the same folder: the site collections are on pages of at most 500 of them (`Report.HtmlRowsPerPage`), one
series per category, worst first. Open the entry page: its *Site collections* section lists the pages, and a
risk indicator opens the first page that has a site collection that raises it, with the filter on (`#ind=...`
in the address). That page links to the previous and the next page that have the indicator, and its search,
sort and details work on the page. Keep the pages together: they link to each other with relative links, so the
folder can be moved, zipped and sent. The manifest lists the pages in `Files.InventoryHtmlPages`.

- **Summary, risk indicators, alerts and migration waves** come first.
  - The **risk indicators** are a ranked list: each signal that at least one site collection
    raises has a bar for the share of site collections, with the count, grouped by the severity
    of its alert (High blocks or breaks a migration, Medium needs a plan or a check, Low is
    information to pass on, like the [alerts](Alerts)). A signal that has no alert has its own
    severity. The signals that no site collection raises are named on one line. Click an
    indicator to filter the inventory table to the site collections that raise it; click it
    again, or the button that appears next to the filters, to remove the filter.
  - The **alerts** are lines with their severity, name and number of affected site collections.
    Open one to read what it means, what to do about it and the Microsoft Learn page.
  - The **modern experience readiness** section is in the report of the
    [`SharePointOnPrem` mode](Configuration#targetmode-section) only, after the alerts. It says how
    many assessed site collections have a blocker of the modern experience (a custom master page,
    an alternate CSS URL, publishing features, XSLT list views, script web parts, an opt-out of the
    modern list experience, lists forced to classic), how many site collections have each kind and how
    many items are behind it, and lists the site collections that have a blocker, the most kinds
    first, then the highest score, at most 100 of them. A site collection whose assessment is
    partial is marked, because its counts are lower bounds. The section also says in how many site
    collections the web part scan reached its cap (`MaxItemsForWebPartScanPerLibrary`): a script web
    part may have been missed there, and the number of script web parts is shown as "at least". The
    `ModernBlockerCount` and `ModernBlockers` columns of the CSV and JSON files hold the same for all
    of them.
  - The **migration wave plan** gives, for each wave, the number of site collections, their
    content and how many of them are partial. The `Needs review` wave holds the Simple site
    collections whose assessment is partial, and the summary says how many wait there.
  - The **score drivers** section says what makes the score, which the categories hide: one signal
    with a large weight and a large value can hold most of it. A first table gives, for each
    category, its site collections, its lowest and highest score, the signals that weigh most in it
    with their share (those under 1% are left out) and the blocking signals that set it. A second
    table gives the ten signals that add the most to the score: the site collections that raise it,
    its share of the score and the site collections where it adds more than any other signal
    (*Weighs most in*). A weight below 0 gives a contribution below 0: the shares are parts of the
    sum of the sizes of the contributions, so it has a negative share, and the signals are ordered
    by size. When one signal holds half of the score or more, a note says so; the share is measured
    on the whole inventory and does not say that the signal sets the category of every site
    collection that has it, because a blocking signal sets its category whatever its weight. If that
    is not what you want, change its weight, or limit what it can add to a site collection with
    [`Caps`](Configuration#caps), in the [Scoring section](Configuration#scoring-section) of the
    settings: when a cap cut what a signal added, the table has a *Capped in* column that counts the
    site collections where it did. The numbers come from the `Reasons` column, which says what each
    signal added to the score of a site collection (and where a cap cut it), so the section has
    nothing to configure. The `Reasons` column rounds each contribution to two decimals, so a signal
    that adds less than 0.005 is written as `+0` and cannot be read back: the site collections whose
    score has no readable signal are counted in a note under the tables and are not part of the
    shares. A partial assessment gives a score that is a lower bound, as everywhere else, and a
    failed one has no score and is not counted.
- **Site collections** is the inventory table, right after the wave plan. Each site collection
  has one row with its title and URL, category, score, wave, size, template, last modification,
  status and reasons, **worst first** (not assessed, Blocking, Complex, Moderate, then Simple, by
  score). The reasons that block a site come first in the row. Open the row (the arrow on its
  left) to see the context of the site collection (web application, content database,
  authentication, template language, number of webs, content types), **the signals it raises**
  with their count and examples, its assessment warnings and its full reasons. A signal that is
  at zero is not listed. Click a column heading to sort, use the category buttons to filter, and
  type in the search box to find a site collection by name, URL, template or signal; the count
  next to them says how many site collections are shown.
- **Farm solutions, custom farm features, solution packages, custom event receivers, workflow associations, authentication, web application
  policies, content types, managed metadata, external lists, BCS applications, Secure Store
  applications and profile property mappings** follow. The *Custom farm features* section is there when
  a site collection activates a feature of a custom farm solution: it says which features and which
  solutions are behind `UsesCustomFarmFeature` and `UsesFullTrustCode`, in a table by farm solution and a
  table by feature, with the site collections and the activations (the webs, for a feature of Web scope),
  and the detail of a site collection names the features and the solutions that it activates. The *Solution packages* section is there
  only when the run inspected packages (`-ExportSolutionPackage` or `-SolutionPackagePath`): it
  shows what each package holds, how it compares with the farm solution it matches, and the farm
  solutions that have no inspected package. The *Custom event receivers* section is there when a site collection has some: it
  lists, by assembly, the classes, receivers and site collections behind `EventReceivers`,
  and the solution that ships the assembly when the packages were inspected; a note says how many
  receivers it accounts for when that is fewer than the `EventReceivers` column (a site collection
  keeps its first 200 assemblies and classes, and one whose detail could not be built has none). The assemblies that the settings
  ignore (`EventReceivers.IgnoreAssemblies`) are not in that table: a table of their own, below it, gives their
  receivers, classes and site collections, with the same kind of note when it accounts for fewer receivers than
  the `IgnoredEventReceivers` column. When the counted receivers have no row at all, the section says so and does
  not say that nothing is counted. The *Workflow
  associations* section is there when a site collection has some: it lists the classic workflow
  associations behind `Workflow2010Count`, the counted ones with the most running instances first,
  with their web, their list or library and their running instances; a note says how many it
  accounts for when that is fewer than the two columns (a site collection whose detail could not be
  built is missing). The managed
  metadata, external list, BCS, Secure Store, profile property mapping, farm solution, solution
  package, event receiver, workflow association and full-trust site tables show at most 200 rows and say how many are
  not shown and which files hold all of them. The content types are not listed in the report,
  because there are thousands of them: it shows how many definitions and list bindings there
  are, and the `*-contenttypes-*` files hold every row.

The fields of the web application sections (browser file handling, policies, authentication)
are shown once per web application in their section, not on every site collection.

### Content-type detail

The `*-contenttypes-*` files retain `SiteUrl`, `WebUrl`, `Scope` (`Web` or `List`),
`ListTitle`, `ListUrl`, `ContentTypeId`, `ParentContentTypeId`, `Name`, `Group`,
`FieldCount`, `FieldTypes`, `DocumentTemplateUrl`, `Hidden`, `ReadOnly` and `Sealed`.
List-specific IDs are kept alongside their parent IDs rather than merged into site
definitions. Field types and template URLs are review leads, not a complete schema
export or proof of a WSP dependency. Standard types are included and are not
automatically classified as custom or blocking. Collection happens during the existing
site walk; it does not add a separate full-site scan.

### Managed metadata detail

The `*-managedmetadata-*` files hold one row per list or library with at least one visible
managed metadata column, like the SMAT Managed Metadata Columns report: `SiteUrl`,
`WebUrl`, `ListTitle`, `ListUrl`, `ListTemplate`, `ListType`, `ListItemCount`,
`ItemLastModifiedDate` (as SharePoint returns it, written as `yyyy-MM-dd HH:mm:ss`),
`ManagedMetadataColumnCount`, `ManagedMetadataColumns` (column titles separated by `; `)
and `TermSetIds` (the distinct term set GUIDs the columns use, separated by `; `). The
list creator that SMAT reports is not collected. Rows are only written for lists whose
columns and properties could all be read: an unreadable list marks the site `Partial`
with a warning, so check `CustomizationInventoryComplete` before treating the files as
complete.

Managed metadata columns take their values from the term store. They usually migrate
with their list, as long as the term sets they use are migrated too:

1. Size the work with the per-site `ManagedMetadataListCount` and
   `ManagedMetadataTermSetCount`, and the `TermSetIds` column to see which sites share a
   term set.
2. Migrate these lists close to the term store migration rather than long before or
   after it.
3. After the migration, check that items in these lists can still be created and edited.

Term sets appear as IDs because the inventory never queries the term store service. To
find the name of a term set, match its ID with the **Unique Identifier** shown on the
General tab of the term set in the Term Store Management Tool.

### External lists and BCS applications

The `*-externallists-*` files hold one row per external list: `SiteUrl`, `WebUrl`,
`ListTitle`, `ListUrl` and the BCS binding SharePoint stores with the list,
`LobSystemInstance`, `EntityNamespace` and `Entity`. The binding is read from the list
definition, so neither the Business Data Connectivity (BDC) service nor the external
system is called. Item counts and dates are not collected because the items are not stored
in SharePoint, and the list creator that SMAT reports is not collected. A list whose
binding cannot be read is still counted in `ExternalListCount`, so it cannot hide a
blocking signal, but its row is left out of the files and the site is marked `Partial`
with a warning: check `CustomizationInventoryComplete`.

The `*-bcs-*` files hold one row per BCS LOB system defined in the farm, like the SMAT BCS
report: `WebApplicationUrls`, `BdcServiceApplicationId`, `LobSystemName`, `LobSystemType`
(`Database`, `WebService`, `Wcf`, `DotNetAssembly`, `Custom` or `OData`),
`LobSystemInstances`, `EntityCount` and `LobEntities` (`namespace.name`, at most 20 names).
The BDC service application of each web application is found through the service
application proxy group of the web application and read through its proxy, for the default
(non-tenant) partition, so a web application without any site collection is read too, and
a web application whose proxy group has no BDC proxy simply has no BCS. Web applications
that share a BDC service application report its LOB systems once, with every web
application that sees it; a store is identified by `BdcServiceApplicationId`, never by a
catalog ID, which only identifies an object inside one store. Connection settings,
credentials and Secure Store targets are not read, and the external systems are not
contacted. A web application or LOB system that cannot be read
is reported as a warning in the run log and marks the BCS report partial: the
`BcsInventoryPartial` alert, `Summary.BcsInventoryComplete` in the manifest and a note in
the HTML report say that BCS applications may be missing.

Microsoft retired BCS in SharePoint Online (SharePoint in Microsoft 365) on 30 September
2024: external lists, external columns, external content types and hybrid BCS solutions are
no longer available there, and there is no direct migration. See
[Business Connectivity Services (BCS) retirement in Microsoft 365](https://learn.microsoft.com/en-us/sharepoint/business-connectivity-services-retirement).
To plan the work:

1. List the BCS applications in `*-bcs-*`, then find who uses them in `*-externallists-*`
   by matching `LobSystemInstance` with `LobSystemInstances`.
2. For each external system, plan a replacement of the scenario. Microsoft recommends
   Power Apps, which reaches many data sources through connectors and on-premises data
   through the on-premises data gateway.
3. BCS is not retired in SharePoint Server Subscription Edition, so a target that stays
   on-premises can keep using it.

In the example configuration a site with external lists is classed **Blocking** (category
4), like a site with InfoPath forms, because the scenario has to be rebuilt. The site
collection itself can still be migrated without those lists. Remove `ExternalListCount`
from `BlockingSignals` to treat it as remediation instead.

### Secure Store applications

The Secure Store Service stores credentials and maps them to the identity of a user or a group.
A *target application* is one of these mappings, and the solutions refer to it by its ID: a BCS
external list, an Excel Services data connection, a PerformancePoint data source and the like.
Secure Store applications are not migrated to SharePoint Online, so the ones that are still
needed have to be created again in the target. The `*-securestore-*` files hold one row per
target application, like the SMAT Secure Store report:

| Field | Description |
| --- | --- |
| `WebApplicationUrls` | The web applications that use the Secure Store, separated by `; ` |
| `SecureStoreProxyName` / `SecureStoreProxyId` | The Secure Store proxy that those web applications use. A store is identified by its proxy, so web applications that share one report its applications once |
| `Name` | The target application ID: the unique name that the solutions use to refer to it (SMAT calls it both `ApplicationID` and `Name`) |
| `FriendlyName` | The display name |
| `ContactEmail` | The contact e-mail address of the application. It is personal data: it is in these files only, never in the HTML report |
| `ApplicationType` | `Individual`, `Group`, `IndividualWithTicketing`, `GroupWithTicketing`, `RestrictedIndividual` or `RestrictedGroup`. The target only supports the Group Restricted type, which is `RestrictedGroup` |
| `CredentialManagementUrl` | The URL where the users manage their credentials, when the application has one |
| `TicketTimeoutMinutes` | The ticket time-out in minutes: from 1 for a type with tickets, 0 for the others ([MS-SSWPS](https://learn.microsoft.com/en-us/openspecs/sharepoint_protocols/ms-sswps/bbd7588a-abb2-46ab-96f3-fe4d027b8c3d)) |

The Secure Store service application of each web application is found through the service
application proxy group of the web application, and read with `Get-SPSecureStoreApplication`
through the service context of that group, for the default (non-tenant) partition. No site
collection is needed, so a web application without any site collection is read too, and a web
application whose proxy group has no Secure Store proxy simply has no Secure Store (when no web
application has one at all, the run log says so: a farm without the Secure Store service has none,
and a proxy type that is not recognized would look the same). Web applications that share a
Secure Store proxy report its applications once, with every web application that sees it. A
service context binds the default Secure Store proxy of its group, so that proxy identifies the
store: a group that holds several is read through its default one, and groups that hold the same
proxies with other defaults are read once each. A proxy that is the default of no group that was
read cannot be read, and neither can the applications of a group whose default cannot be told:
the report is partial. The fields of the applications and the credentials are never read, and no
external system is contacted.

A web application, proxy or application that cannot be read is reported as a warning in the run
log and marks the Secure Store report partial: the `SecureStoreInventoryPartial` alert,
`Summary.SecureStoreInventoryComplete` in the manifest and a note in the HTML report say that
Secure Store applications may be missing.

**Run the inventory as an administrator of the Secure Store service application.** The service
lists the target applications that the caller administers, and all of them only for a caller with
the permission of a service administrator, so an account that does not administer the Secure
Store gets a shorter list, with no error that the inventory could see. Compare the number of rows
with the Secure Store page of Central Administration.

To plan the work:

1. List the applications in `*-securestore-*`, and ask the owners of the solutions that use them
   which ones are still needed. The `*-externallists-*` and `*-bcs-*` files tell which external
   lists and LOB systems rely on one.
2. Create the ones that are needed in the Secure Store of the target during the migration tests,
   as Group Restricted applications, and enter their credentials again: the inventory does not
   read credentials and they are not migrated.
3. After the migration, check that the solutions that use them work as expected.

The member names of the object that `Get-SPSecureStoreApplication` returns are not documented, so
the inventory reads the ones of the contract of the service and of the parameters of
`New-SPSecureStoreTargetApplication`. If a farm names them differently, the warning of the run
lists the members that the object has.

### User profile property mappings

In the source farm, a profile property of the User Profile service can be mapped to an attribute of a
data source, Active Directory or a Business Connectivity Services connection, to be filled in or
exported. SharePoint Online fills a fixed set of properties from Microsoft Entra ID, which cannot be
configured with other mappings: a value that the default properties do not carry has to be pushed into
the profiles by a program of your own (see
[SharePoint user profile properties now writable with CSOM](https://learn.microsoft.com/en-us/archive/blogs/vesku/sharepoint-user-profile-properties-now-writable-with-csom)).
The `*-profilemappings-*` files hold one row per mapping, like the SMAT Custom Profile Property Mappings
report:

| Field | Description |
| --- | --- |
| `WebApplicationUrls` | The web applications that use the User Profile service, separated by `; ` |
| `UserProfileProxyName` / `UserProfileProxyId` | The User Profile proxy that those web applications use. A service is identified by its proxy, so web applications that share one report its mappings once |
| `ConnectionName` / `ConnectionType` | The synchronization connection, and its type (`ActiveDirectoryImport`, `BusinessDataCatalog`, `ActiveDirectory` and the other values of the connection type) |
| `PropertyName` / `PropertyDisplayName` | The profile property, by its name (the one that cannot change) and its display name |
| `PropertyMapping` | The attribute of the data source that the property is mapped to |
| `Direction` | `Import` when the value is pulled from the data source, `Export` when it is pushed to it. An Active Directory import connection only imports |
| `PropertyLength` | The length of the property |
| `PropertyUsage` | The number of profiles that have the property, as the User Profile service reports it. The documentation does not say whether a profile with an empty value counts; it is empty when it cannot be read |
| `SynchronizedInSharePointOnline` | `True` when SharePoint Online fills the property: its internal name is one of the properties of the fixed list that Microsoft documents (see below) |
| `BuiltInProperty` | `True` when SharePoint ships the property (its name is one of the `PropertyConstants` of the User Profile service), `False` for a property that an administrator added, empty when that list could not be read (the report is then partial: every mapping of a property that SharePoint Online does not fill is reported as a possible custom one) |

Every mapping is listed, as the default mappings of SharePoint that SharePoint Online does not fill are
in the SMAT report (the Phonetic Search properties, for example): they need nothing unless something
relies on them. A mapping is a **custom** one, and raises the `ProfilePropertyMapping` alert (once per
connection, with the number of its mappings), when `SynchronizedInSharePointOnline` is `False` and
`BuiltInProperty` is not `True`. The properties that SharePoint Online fills are those of this fixed list
([User profile synchronization](https://learn.microsoft.com/en-us/sharepoint/user-profile-sync)):
`AccountName`, `UserName` and `SPS-UserPrincipalName` (from UserPrincipalName), `PreferredName`
(DisplayName), `FirstName` (GivenName), `LastName` (sn), `WorkPhone` (telephoneNumber), `WorkEmail` and
`SPS-SipAddress` (proxyAddresses), `Office` (PhysicalDeliveryOfficeName), `Title` and `SPS-JobTitle`
(Title), `Department` and `SPS-Department` (Department), `PublicSiteRedirect` (WWWHomePage),
`SPS-MUILanguages` (PreferredLanguage), `SPS-HideFromAddressLists` (msExchHideFromAddressList) and
`Manager`. The page gives display names, so the list of the toolkit holds the internal name of each of
those properties. A property is identified by its internal name, in any case, and never by its display
name, which anybody can give to a property of their own: a custom property that is displayed as
`Work Email` is a custom property.

The User Profile service application of each web application is found through the service application
proxy group of the web application, and read with the configuration manager of the service through the
service context of that group, for the default (non-tenant) partition. Web applications that share a User
Profile proxy report its mappings once, with every web application that sees it. A service context binds
the default User Profile proxy of its group, so that proxy identifies the service: a group that holds
several is read through its default one, and groups that hold the same proxies with other defaults are
read once each. A proxy that is the default of no group that was read cannot be read, and neither can the
connections of a group whose default cannot be told: the report is partial. A farm where no web
application has a User Profile proxy at all gets a complete, empty report, and the run log says so.
The mappings of a connection are read from its `PropertyMapping`; an Active Directory import connection,
which is the default of SharePoint Server 2016 and later, has none, and its mappings are read from the
method that SharePoint itself uses for them, which is not public. No profile is read and no connection is
contacted. A web application, a connection or a mapping that cannot be read, and the list of the properties
that SharePoint ships when it cannot be read, are reported as warnings in the run log and mark the report
partial: the `ProfilePropertyMappingInventoryPartial` alert, `Summary.ProfileInventoryComplete` in the
manifest and a note in the HTML report say that mappings may be missing or called custom by mistake.

**Run the inventory as an administrator of the User Profile service application** (the farm account is one):
without the permission the connections cannot be read, and the report is partial.

To plan the work:

1. List the custom mappings in `*-profilemappings-*` and find out with the owners which of them something
   relies on: a SharePoint add-in, a company portal, a search scope. `PropertyUsage` tells whether the
   property has values.
2. For each value that is still needed, plan the program that pushes it into the profiles of the target
   after the migration, and test it.
3. If the Secure Store report has target applications that are related to the user profile, look at the
   mappings of the Business Connectivity Services connections of this report to see whether they are in
   use, as the SMAT page of the Secure Store says.

The member names of the objects that the User Profile service returns are those of its documentation,
except for the mappings of an Active Directory import connection, which are read by reflection. If a farm
names them differently, the warning of the run says which connection could not be read and why.

### SharePoint alerts

A SharePoint alert is an "Alert Me" subscription: a user asks to be notified when a list,
a list item or a custom object changes. Migration tools do not migrate them, and Microsoft
retired SharePoint Alerts in SharePoint Online from July 2026: new alerts cannot be created
and existing ones stop working (see
[SharePoint Alerts retirement](https://support.microsoft.com/en-us/sharepoint/admin/sharepoint-alerts-retirement)).
The notifications that users rely on have to be rebuilt with SharePoint rules or Power
Automate. The `*-sharepointalerts-*` files give you what you need to plan that, like the SMAT
Alerts report. They hold one row per alert, for every user of every web:

| Field | Description |
| --- | --- |
| `SiteUrl` / `WebUrl` | The site collection and the web that hold the alert |
| `AlertId` / `Title` / `AlertTemplateName` | The alert, its title and its template (for example the one for a document library) |
| `AlertType` | `List`, `Item` or `Custom` |
| `ListUrl` / `ListId` / `ItemId` | What the alert is on: the list URL relative to the web and its ID for a list or item alert, plus the item ID for an item alert. Empty for a custom alert, and `ListUrl` is also empty when the list no longer exists |
| `EventType` | What triggers it: for example `All`, `Add`, `Modify` or `Delete` |
| `AlertFrequency` / `AlertTime` | `Immediate`, `Daily` or `Weekly`. `AlertTime` is the time the digest is sent and is empty for an immediate alert |
| `Status` | `On`, `Off` or `Error` |
| `DeliveryChannels` / `AlwaysNotify` | How it is delivered, and whether a digest is sent even when nothing changed |
| `DynamicRecipient` / `Filter` | The dynamic recipient field and the CAML filter of the alert, when it has one |
| `UserId` / `UserLoginName` | The owner of the alert: the user ID in the site and the login name (empty when `SharePointAlerts.IncludeUserLogin` is `$false`) |

`UserLoginName` is personal data, which is why these files are not part of the HTML report:
handle them like any export that names users. It is empty when the owner is a system alert
or no longer exists in the site. The HTML report shows the number of sites with alerts, the
`SharePointAlertCount` column and the `AlertSubscriptions` alert, which has the `Medium`
severity.

To leave the login names out, set `SharePointAlerts.IncludeUserLogin` to `$false` (see
[Configuration](Configuration#sharepointalerts-section)): the column is then empty and the
owners are not looked up. While the login names are collected, the scan logs a notice saying
that the files contain them.

The rows are capped per site collection by `LargeContentThresholds.MaxAlertRowsPerSite`
(5000 by default) while `SharePointAlertCount` stays exact. When the cap is reached, or
when an alert cannot be read, the row is missing and the site is marked `Partial` with a
warning: check `CustomizationInventoryComplete`. The warnings name the first five alerts of
a site that cannot be read and count the others.

To plan the work:

1. Group the rows of `*-sharepointalerts-*` by `SiteUrl` to see which sites have the most
   alerts, and by `UserLoginName` to see which users rely on notifications.
2. Look at `Status`: an alert that is `Off` is not active today, so ask its owner whether the
   notification is still needed before replacing it. An alert without a `UserLoginName` has
   nobody to ask.
3. Rebuild each notification that is still needed with a SharePoint rule or a Power Automate
   flow. Microsoft publishes a Power Automate template for each classic alert scenario (see
   the [retirement page](https://support.microsoft.com/en-us/sharepoint/admin/sharepoint-alerts-retirement)).
   Recreating an alert only applies to a target that still supports them.
4. Tell the users before and after the migration. The
   [Migration Assessment Scan: Alerts](https://learn.microsoft.com/en-us/sharepointmigration/migration-assessment-scan-alerts)
   page describes the SMAT report that these files follow; it predates the retirement.

### Migration categories

- **Category 1 (Simple)** — lift & shift candidates. Group them into the first migration waves.
- **Category 2 (Moderate)** — plan light remediation (workflows to Power Automate, InfoPath to Lists/Power Apps).
- **Category 3 (Complex)** — schedule a partial rebuild (SPFx / Power Platform) and information-architecture review.
- **Category 4 (Blocking)** — treat as dedicated projects: custom full-trust code, custom authentication, or legacy integrations that are not portable as-is.

Use the `Reasons` column to understand why a site scored as it did, and the
`LastModified` field to spot dormant sites you may archive rather than migrate.

## Re-scoring without re-scanning

Because `Measure-SPSSiteComplexity` is a pure function, you can adjust the scoring weights
and re-apply them to a previously exported JSON, without running another farm scan. This is
useful to tune the model quickly.

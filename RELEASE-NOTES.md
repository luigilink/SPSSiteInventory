# SPSSiteInventory - Release Notes

## [2.4.0] - 2026-12-23

This release is for the very large farms, and for what a 0 means. Runs on real farms showed five
things: on a farm of tens of terabytes a scan took too long, and the collectors that read the files
of every library could not be skipped; one antivirus agent registered the same event receiver on
the lists of 190 site collections, so that it made 190 of the 191 rows of the event receivers
report and most of the score of the signal; 172 site collections out of 192 were flagged for a
custom farm feature, and the report could not say which one; a migration that gives every subsite a
site of its own needs one row for each web, and the inventory has one for each site collection; and
a Workflow Manager that was not connected gave a 0 workflow, which proves nothing. 2.4.0 lets you
skip the slow collectors, caps the checked-out files scan and reads the largest site collections
with a light profile, ignores the receivers of an antivirus or a backup agent, names the custom farm
features, writes a web report, and says that a Workflow Manager that cannot be read, like a skipped
collector, was not collected, instead of giving a 0. SPSSiteInventory is still read-only for the
farm and 100% generic (no client-specific value ships in the repository).

It is a minor release: one public function was added (`Get-SPSWebInventory`), the new parameters of
the public functions are optional and come after the existing ones, the settings file of 2.3.x
keeps working unchanged (every new section is optional), and the weights of the signals do not
change. Two results do change, on purpose, without any setting: a library that has more than 2000
checked-out files now gives a lower bound, and a farm whose Workflow Manager is not connected, or
cannot be read, shows empty cells where it showed 0 in the two SharePoint 2013 workflow columns. The
reports gain columns, files, manifest fields and sections, and the log gains lines: read "Upgrading
from 2.3.x" below.

### Highlights

- **The collectors that cost too much can be skipped** (#156). The new optional `Collectors` section
  has `Exclude`, a list of the signals whose collection is skipped on a very large farm:
  `FileVersionCount`, `CheckedOutFileCount`, `HtmlFileCount`, `LargeExcelFileCount`,
  `SiteNotebookCount`, and `AudienceTargetedListCount` or `AudienceTargetedItemCount` (one scan
  gives both). The names are checked when the settings are loaded: an unknown name is refused, and
  so are `Workflow2010Count` and `InfoPathFormCount`, which are mandatory. A skipped signal is not
  collected, which is not the same as 0: its count and its examples are empty in the CSV and JSON
  files, the new `NotCollectedSignals` column names it (as `LowerBoundSignals` does for a capped
  scan), the HTML report shows "Not collected", says how many site collections did not collect it,
  leaves them out of the share of its risk indicator and never says that no site collection has it,
  and the reasons of the score say `not collected: <signal> (not scored)` when it has a weight or is
  blocking, so that a 0 never means "not looked at". A skipped signal that has a weight or is
  blocking raises a warning, and the log lists the skipped collectors. A skipped collector does not
  make the assessment partial. Without the section nothing changes.
- **The checked-out files scan is capped, and the largest site collections can be read with a light
  profile** (#157). `LargeContentThresholds.MaxItemsForCheckedOutFileScanPerLibrary` (2000 by
  default) caps the files that `CheckedOutFileCount` reads in each document library, as the other
  large scans already were. A library that has more leaves the count a lower bound:
  `CheckedOutFileCount` is named in `LowerBoundSignals`, the HTML report shows it as "at least", a
  warning says where the scan stopped and which setting to raise, and the site collection stays
  complete. The new optional `LightScan` section goes further, because on a very large farm a few
  site collections hold most of the content: a site collection whose size is at or above
  `AboveSizeGB` is read without the collectors that `LightScan.Exclude` names (in addition to those
  of `Collectors.Exclude`), and the others are read in full. The skipped signals are not collected,
  and the reports say so as above. The new `ScanProfile` column says `Light` or `Full`, the HTML
  report has a "Scan profile" row in the detail of a light site collection and a line in its summary
  (how many, the content that they hold and its share), and the manifest has
  `Summary.LightScanSiteCount`. Before the scan, the log says how many site collections reach the
  size, so that the threshold can be moved. A light site collection is not partial, and one whose
  size is not known is read in full.
- **The event receivers that are not business code can be ignored** (#162). An antivirus or a backup
  agent registers its receivers on the lists of every site collection, so that one assembly can
  make almost all the receivers of a farm and most of the score of the signal. The new optional
  `EventReceivers` section has `IgnoreAssemblies`, a list of assembly names or wildcard patterns
  (matched without regard to case against the name of the assembly and its full name, for example
  `TrendMicro.PortalProtect.*`) whose receivers are left out of the `EventReceivers` signal, and so
  out of the score. An ignored receiver is not lost: the new `IgnoredEventReceivers` column counts
  it for each site collection, the event receivers report lists it with the new `Ignored` column set
  to `True`, and the HTML report shows the ignored assemblies in a table of their own. When one
  assembly that is not ignored makes more than half of the receivers of a farm (at least 100), the
  log warns, names it and gives the line to add to the settings. Without the section nothing is
  ignored, and the signal, the score and the reports are the same as before.
- **The custom farm features that a site collection activates are named** (#163).
  `UsesCustomFarmFeature` and `UsesFullTrustCode` said that a site collection activates a feature
  of a custom farm solution, and not which one, so the site collections could not be grouped by the
  kind of space they are. The new `CustomFarmFeatureCount`, `CustomFarmFeatureSolutions` and
  `CustomFarmFeatureExamples` columns give the number of features, the farm solutions behind them
  and up to five of them, and the new `*-custom-farm-features-*` CSV and JSON files have one row for
  each feature and scope that a site collection activates (its id, name, title and scope, the farm
  solution that ships it, whether that solution is full-trust code, the number of activations and
  the first web). A feature of Web scope is one row with the number of webs, so the files stay
  small. The HTML report gets a *Custom farm features* section, by farm solution and by feature, and
  the detail of a site collection names its features and solutions. The title is the one that
  SharePoint gives (the farm-solution JSON file has a new `FeatureDetails` with the id, name, title
  and scope of the features of each solution), or the one of the inspected package when the farm
  gives none. The score and the two flags do not change.
- **A web report, for the migrations that give every subsite a site of its own** (#164). The
  inventory has one row for each site collection, and a subsite only shows as a count and a few
  examples. The new optional `WebReport` section has `Enabled` (`$false` by default): when it is
  `$true`, the scan reads the webs a second time, in a phase of its own after the collection of the
  signals (the new public function `Get-SPSWebInventory` reads the webs of one site collection),
  and writes the new `*-webs-*` CSV and JSON files, with one row for each web, the root web
  included: its URL and title, its depth, its relative URL and its parent, its template and
  language, whether it has unique permissions, the date of its last item, its lists and libraries,
  the custom farm features that it activates and the time that it took to read it. A value that
  cannot be read is empty and the row is marked partial, never 0. A site collection whose webs
  cannot be listed (one that is locked with NoAccess, for example) is a warning of the log and gets
  one row, for its root web, that says so. The manifest lists the files and has `Summary.WebCount`,
  and the log gives the time of each site collection and the slowest webs. The HTML report is not
  changed, and the size of a web is not read. Without the section nothing changes: no web file is
  written and the webs are read once.
- **A Workflow Manager that cannot be read is no longer reported as 0 workflow** (#134).
  `Workflow2013Count` and `Workflow2013RunningInstanceCount` stayed at 0 when Workflow Manager was
  not connected to the web application of a site collection, so that a 0 did not prove that a farm
  had no SharePoint 2013 workflow. They are now not collected there, as for a skipped collector:
  they are empty in the CSV and JSON files, `NotCollectedSignals` names them (the `*-workflows-*`
  files, which hold them, get that column), the HTML report shows "Not collected" and leaves the
  site collections out of the share of the risk indicator of the running instances, and the reasons
  of the score say `not collected: <signal> (not scored)` when the signal has a weight. A 0 in
  these columns now always means that none was found. Two cases are told apart. A Workflow Manager
  that is not connected (`IsConnected` is false) is a setting of the farm: the log warns once for
  each web application and names the first site collection, a box of the HTML summary says how many
  site collections could not read it and what to do (connect the web application, or repair the
  connection), the manifest has `Summary.WorkflowManagerUnreadSiteCount`, and the assessment is not
  partial, so that the category, the wave and the score of a farm that has none do not change. One
  that cannot be checked or read (the manager cannot be created, `IsConnected` cannot be read,
  access is denied, or the site collection refuses the call, as one that is locked read-only does)
  makes the site collection partial, with a warning that gives the reason, and the site collection
  no longer gets the partial sum of its webs as a count. When only the instance API is not
  available, only `Workflow2013RunningInstanceCount` is not collected, and a box of its own says so,
  because the connection is not the remedy.
- **The permission levels are still matched by name, and the pages say why** (#136). Recognizing
  the levels that SharePoint provisions without their name (by their id, their base permissions or
  their description) was investigated and is not done: those values cannot tell a provisioned level
  from a custom one reliably, and matching on them would hide custom levels. The levels are still
  recognized by name (`PermissionLevels.BuiltInNames`), and the Configuration wiki page and the
  code give the reason. The results do not change.

### Upgrading from 2.3.x

- **Settings.** Nothing is required: the settings file of 2.3.x keeps working unchanged. Both
  example files gain `LargeContentThresholds.MaxItemsForCheckedOutFileScanPerLibrary = 2000` (the
  value that is used when the setting is absent) and, in comments, the four optional sections
  `Collectors`, `LightScan`, `EventReceivers` and `WebReport`. A section that you add is checked
  when the settings are loaded: a setting that does not exist, a collector name that is unknown or
  mandatory, and a value out of range are refused, with a message that says what to write, before
  any site collection is read.
- **Results.** Without a new setting, the signals, their weights, the categories and the alerts are
  those of 2.3.x, with two exceptions, on purpose. A document library that has more than 2000
  checked-out files, whose count was exact, now gives a lower bound (`at least`, named in
  `LowerBoundSignals`): raise `MaxItemsForCheckedOutFileScanPerLibrary` to count them all. And a
  farm whose Workflow Manager is not connected, or cannot be read, shows empty cells where it showed
  0 in `Workflow2013Count` and `Workflow2013RunningInstanceCount`: read the columns by name, and
  take an empty value for not collected. Its score, its categories and its waves do not change. A
  Workflow Manager that cannot be checked or read is a different case: a manager that cannot be
  created used to give a 0 without a word, and now makes the site collection partial, with a
  warning that gives the reason.
- **Files and manifest.** The site CSV and JSON gain six columns: `NotCollectedSignals`,
  `ScanProfile`, `IgnoredEventReceivers`, `CustomFarmFeatureCount`, `CustomFarmFeatureSolutions`
  and `CustomFarmFeatureExamples`. `NotCollectedSignals` is also in the `*-permissions-*`,
  `*-large-content-*`, `*-collaboration-*` and `*-workflows-*` files, and `LowerBoundSignals` can
  name `CheckedOutFileCount`. The event receivers report gains `Ignored`, and the farm-solution JSON
  gains `FeatureDetails`. The `*-custom-farm-features-*` CSV and JSON files are written on every
  run (they are valid and empty when no site collection activates a custom feature), and the
  `*-webs-*` files only when `WebReport.Enabled` is `$true`. The manifest gains
  `Files.CustomFarmFeaturesCsv`, `Files.CustomFarmFeaturesJson`, `Files.WebsCsv` and
  `Files.WebsJson`, and `Summary.WebCount`, `Summary.LightScanSiteCount` and
  `Summary.WorkflowManagerUnreadSiteCount`. They are additive: `ReportPackVersion` stays `1.0`. Read
  the files by column name, not by position.
- **HTML report.** A new *Custom farm features* section. The summary has a box for the signals that
  were not collected (the collectors that the operator skipped, a Workflow Manager that could not
  be read, and the running instances when their API is not available) and a line for the site
  collections that were read with the light profile. The detail of a site collection shows "Not
  collected", its scan profile, its custom farm features and solutions, and the counts that reached
  a cap as "at least"; the event receivers section has a table of the ignored assemblies.
- **Log.** The log gains the list of the collectors that are skipped, with a warning for a skipped
  signal that has a weight or is blocking; the number of site collections that reach
  `LightScan.AboveSizeGB` and the share of the content that they hold; the warning that names an
  assembly that makes more than half of the event receivers; a warning where a checked-out files
  scan stops at its cap; the time of each site collection and the slowest webs when the web report
  is on; and, once for each web application whose Workflow Manager is not connected, the warning
  that says so.
- **Public functions.** One was added, `Get-SPSWebInventory`, which reads the webs of one site
  collection for the web report. `Export-SPSInventoryReport` has two new optional parameters,
  `-CustomFarmFeatures` and `-Webs`, `ConvertTo-SPSInventoryHtml` has one, `-CustomFarmFeatures`,
  and `Get-SPSSiteCustomization` has three, `-ExcludedCollector`, `-IgnoredEventReceiverAssembly`
  and `-CustomFeatureCatalog`. No parameter of 2.3.x changed position, so that a call of 2.3.x that
  gives parameters by position keeps its meaning. The parameters of `Invoke-SPSSiteInventory.ps1`
  and of `Test-SPSSiteInventoryReadiness.ps1` do not change.

### Known issues

- **Found on a real farm, not fixed yet.** On a farm whose interface is not in English, the
  permission levels that SharePoint provisions are reported as custom, because they are recognized
  by their English names (#136): the French names are in the Configuration page, and for another
  language fill `PermissionLevels.BuiltInNames`, as the warning of the run advises. Recognizing them
  in any language, without a list, was investigated in 2.4.0 and is not done.
- **The categories of a farm are yours to tune.** The *Score drivers* section shows what makes the
  score, and `Scoring.Caps` limits what one signal adds, but what that does to the categories
  depends on the farm (#138, still open). On the saved report of one real farm, a cap on the
  receivers alone moved at most 2 of 23 site collections out of the Complex category, because their
  other signals already put them above the threshold; capping the few signals that have the largest
  values brought the scores together, and the thresholds then decided the categories. 2.4.0 takes
  away two things that hid the picture on a real farm: `EventReceivers.IgnoreAssemblies` leaves an
  antivirus agent out of the score, and the custom farm features files say which feature is behind
  `UsesCustomFarmFeature`, which the example settings for a migration to SharePoint Online treat as
  blocking. Read the *Score drivers* section on your first inventory with them, set caps on the
  signals that weigh a lot, and move the thresholds if the categories still do not spread.
- **A very large farm is still long to scan.** `Collectors.Exclude`, the cap on the checked-out
  files and `LightScan` bound or skip what is slow, but the scan reads one site collection at a time
  and cannot be resumed when it stops (#158 and #159, planned for 2.5.0).
- **Partly tested on a farm.** A lab farm (Windows PowerShell 5.1, fewer than thirty site
  collections) ran the new scans, each one compared with the outputs of the version before it: with
  its setting left out, the outputs were the same, apart from the new columns, files and manifest
  fields. The custom farm features ran in a scan as long as before (1 min 56 s against 1 min 59 s);
  no site collection of the lab activates a feature of Site scope, so that scope is tested with
  stand-ins. The web report gave one row for each of the 33 webs of 28 site collections (the sum of
  their `SubWebCount`), the right depth and parent for a site collection of five subsites on three
  levels, and an incomplete row for the one that is locked with NoAccess, and it added less than two
  seconds to a scan of about two minutes. The cap of the checked-out files gave a lower bound ("at
  least 1" with a cap of 1) and the warning that says where the scan stopped. The light profile read
  9 site collections of 29 lightly with a low `AboveSizeGB`, left the others as they were, and added
  up with `Collectors.Exclude`. Where Workflow Manager is connected, the lab gave the same results
  as before, apart from a site collection that is locked read-only, which Workflow Manager refuses
  to read and which is now reported as not collected. Not seen on a farm yet: a Workflow Manager
  that is not connected, which the lab cannot reproduce, and `EventReceivers.IgnoreAssemblies`; they
  are tested with stand-ins. Please report anything that looks wrong in the new files, in
  `NotCollectedSignals` or in the new log lines.
- **Still open from 2.1.0.** The Secure Store, profile property mapping, audience targeting and site
  notebook scans read members of SharePoint objects that Microsoft documents only in part. They are
  tested with stand-ins, and a run on a farm settles them: when a member differs, the run log
  carries a warning that names it and the report is marked partial. `JSLink`, the client-side
  rendering of the views and of the fields, is not collected yet: see "What is not collected yet" in
  the [Configuration](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration) wiki page.

### Notes

- The inventory requires Windows PowerShell 5.1 (the SharePoint Server object model); do not use
  PowerShell 7. The offline inspection of WSP packages needs no farm: it runs on PowerShell 5.1 or
  later, on any machine, with `expand.exe` on Windows or `cabextract` elsewhere.
- Compatible with SharePoint Server 2016, 2019 and Subscription Edition. A SharePoint that has no
  modern list experience, such as SharePoint Server 2016, has no list experience setting: the two
  signals about it stay 0.
- To test a release on a lab farm, the `tools/lab` folder of the repository (not part of this ZIP)
  builds one test site collection per signal and checks the reports. It writes to the farm, so use
  it on a lab only; see the
  [Lab testing](https://github.com/luigilink/SPSSiteInventory/wiki/Lab-Testing) wiki page. The
  scenarios that need a deployed assembly, a SharePoint 2010 workflow template or Permissive browser
  file handling stay manual.
- See the [wiki](https://github.com/luigilink/SPSSiteInventory/wiki) for setup, configuration and
  usage.

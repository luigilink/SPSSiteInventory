# SPSSiteInventory - Release Notes

## [2.4.0] - 2026-12-23

A minor release for the very large farms, and for what a 0 means. The scan can be made shorter
(skipped collectors, a cap on the checked-out files, a light profile for the largest site
collections), the receivers of an antivirus no longer skew the score, the custom farm features are
named, a web report gives one row for each web, and a Workflow Manager that cannot be read is no
longer reported as 0 workflow. Nothing is required to upgrade and the weights of the signals do not
change, but two results differ at the first run: see "Upgrading from 2.3.x". SPSSiteInventory is
still read-only for the farm and 100% generic.

### Added

- **Skip the collectors that cost too much** (#156). The optional `Collectors.Exclude` skips the
  signals that are slow to collect on a very large farm. A skipped signal is *not collected*, not
  0: empty in the files, named in the new `NotCollectedSignals` column, "Not collected" in the HTML
  report. Off by default.
  [Wiki](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration#collectors-section).
- **The checked-out files scan is capped** (#157). `MaxItemsForCheckedOutFileScanPerLibrary` (2000
  by default) bounds the files read in each library; beyond it the count is a lower bound ("at
  least") and a warning says which setting to raise.
  [Wiki](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration#largecontentthresholds-section).
- **A light profile for the largest site collections** (#157). The optional `LightScan` section
  reads a site collection at or above `AboveSizeGB` without the collectors that its `Exclude`
  names. New `ScanProfile` column.
  [Wiki](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration#lightscan-section).
- **The event receivers of an antivirus or a backup agent can be ignored** (#162).
  `EventReceivers.IgnoreAssemblies` leaves them out of the signal and the score; they stay counted
  in `IgnoredEventReceivers` and listed with `Ignored` set to `True`.
  [Wiki](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration#eventreceivers-section).
- **The custom farm features are named** (#163). New `CustomFarmFeature*` columns, new
  `*-custom-farm-features-*` CSV and JSON files (one row for each feature that a site collection
  activates) and a section in the HTML report. The score does not change.
  [Wiki](https://github.com/luigilink/SPSSiteInventory/wiki/Usage#output-files).
- **A web report, one row for each web** (#164). The optional `WebReport.Enabled` (off by default)
  writes `*-webs-*` CSV and JSON files, for a migration that gives every subsite a site of its own.
  A value that cannot be read is empty, never 0.
  [Wiki](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration#webreport-section).

### Changed

- **The permission levels are still matched by name** (#136). Recognizing them by id, permissions
  or description was investigated and is not done: it cannot tell them from custom levels reliably.
  [Wiki](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration#permissionlevels-section).

### Fixed

- **A Workflow Manager that cannot be read is no longer reported as 0 workflow** (#134).
  `Workflow2013Count` and `Workflow2013RunningInstanceCount` are *not collected* (empty, named in
  `NotCollectedSignals`) instead of 0. A manager that is not connected is a setting of the farm: one
  warning for each web application and a box in the HTML summary. One that cannot be checked or
  read makes the site collection partial, with the reason.
  [Wiki](https://github.com/luigilink/SPSSiteInventory/wiki/Usage#workflow-manager-that-cannot-be-read).

### Upgrading from 2.3.x

- **Settings.** Nothing is required: the settings file of 2.3.x keeps working. The example files
  gain `MaxItemsForCheckedOutFileScanPerLibrary` and, in comments, the four optional sections
  (`Collectors`, `LightScan`, `EventReceivers`, `WebReport`), which are checked when the settings
  are loaded.
- **Two results change on purpose, with no setting.** A library with more than 2000 checked-out
  files, whose count was exact, now gives a lower bound: raise
  `MaxItemsForCheckedOutFileScanPerLibrary` to count them all. A farm whose Workflow Manager is not
  connected or cannot be read shows empty cells where it showed 0 in `Workflow2013Count` and
  `Workflow2013RunningInstanceCount` (an empty cell is *not collected*), and a Workflow Manager that
  cannot be checked or read makes the site collection partial, with the reason in a warning.
  Scores, categories and waves do not change.
- **Files.** Six new columns in the site CSV and JSON (`NotCollectedSignals`, `ScanProfile`,
  `IgnoredEventReceivers`, `CustomFarmFeatureCount`, `CustomFarmFeatureSolutions`,
  `CustomFarmFeatureExamples`), new files (`*-custom-farm-features-*` on every run, `*-webs-*` with
  `WebReport.Enabled`) and new fields in the manifest and in other reports: see the change log. All
  additive, `ReportPackVersion` stays `1.0`: read the files by column name, not by position.
- **Public functions.** `Get-SPSWebInventory` is new. The new parameters are optional and come
  after the existing ones.

### What has been tested

- 3058 automated tests pass on PowerShell 7 and on Windows PowerShell 5.1 (continuous
  integration), and the code analysis is clean.
- **On a lab farm** (Windows PowerShell 5.1, fewer than thirty site collections), each new scan was
  compared with the outputs of the version before it: with its setting left out the outputs are the
  same, apart from the new columns, files and manifest fields. The web report gave one row for each
  of the 33 webs of 28 site collections and added less than two seconds to a scan of about two
  minutes; the light profile read 9 site collections of 29 lightly with a low `AboveSizeGB`; the
  cap of the checked-out files gave "at least 1" with a cap of 1; where Workflow Manager is
  connected the results are the same, apart from a site collection that is locked read-only, which
  it refuses to read and which is now reported as not collected.
- **Not tried on a farm**: a Workflow Manager that is not connected, `EventReceivers.IgnoreAssemblies`
  and a custom feature of Site scope (stand-ins only). Please report anything that looks wrong in
  the new files, in `NotCollectedSignals` or in the new log lines.

### Known issues

- **Permission levels in a language other than English (#136).** The levels that SharePoint
  provisions are reported as custom, because they are recognized by their English names. The French
  names are in the Configuration page; for another language fill `PermissionLevels.BuiltInNames`.
- **The categories of a farm are yours to tune (#138, still open).** Read the *Score drivers*
  section on your first inventory, set caps (`Scoring.Caps`) on the signals that weigh a lot, and
  move the thresholds if the categories still do not spread.
- **Still open from 2.1.0.** The Secure Store, profile property mapping, audience targeting and site
  notebook scans read members of SharePoint objects that Microsoft documents only in part, and are
  tested with stand-ins: a member that differs is a warning of the log and the report is marked
  partial. `JSLink` is not collected yet.

### Not in this release

- Planned for 2.5.0: resuming an interrupted scan from per-site checkpoints (#159), scanning the
  content databases in parallel (#158) and an offline copy of the documentation in the release
  package (#172). A very large farm is still scanned one site collection at a time.

The inventory requires Windows PowerShell 5.1 (not PowerShell 7) and supports SharePoint Server
2016, 2019 and Subscription Edition. The full list of changes, with the details of each one, is in
the [change log](https://github.com/luigilink/SPSSiteInventory/blob/v2.4.0/CHANGELOG.md). Setup,
configuration and usage are in the [wiki](https://github.com/luigilink/SPSSiteInventory/wiki).

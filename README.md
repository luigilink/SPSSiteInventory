# SPSSiteInventory

![Latest release date](https://img.shields.io/github/release-date/luigilink/spssiteinventory.svg?style=flat)
![Total downloads](https://img.shields.io/github/downloads/luigilink/spssiteinventory/total.svg?style=flat)  
![Issues opened](https://img.shields.io/github/issues/luigilink/spssiteinventory.svg?style=flat)
[![Contributor Covenant](https://img.shields.io/badge/Contributor%20Covenant-2.1-4baaaa.svg)](CODE_OF_CONDUCT.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

**SPSSiteInventory** is a PowerShell toolkit that inventories on-premises **SharePoint Server** site collections and **categorizes them by migration complexity** (Simple → Moderate → Complex → Blocking) to prepare a move to **SharePoint Online**.

It is read-only by design and produces a scriptable, diff-friendly CSV/JSON inventory plus a shareable, self-contained HTML report that feed a migration wave plan. With `TargetMode = 'SharePointOnPrem'` in the settings, the same inventory plans the **modernization of the farm** instead (Modern-ready → Light remediation → Rebuild (SPFx) → Blocked), with its own example settings file (see the [Configuration reference](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration#targetmode-section)).

Compatible with **SharePoint Server 2016, 2019 and Subscription Edition**.

## Why

Microsoft's assessment tooling has shifted: **SMAT reached end of support on 1 October 2026**, and the **SPMT scan** capability now covers content inventory and migration risks. Neither produces a **business-complexity categorization** correlated with the farm's custom code (which full-trust solution feeds which site). SPSSiteInventory fills that gap: a configurable scoring engine turns raw customization signals into an actionable 1–4 category, so you know which sites are quick wins and which need a project.

## What it collects

- Site identity and volumetry (URL, template, size, sub-webs, last activity). Personal sites (My Sites) and site masters are left out by default, because they are not sites to migrate; the `Scope` settings bring them back
- Customization and readiness signals: 2010 vs 2013 workflows (including running-instance coverage), site-template compatibility (unsupported/review), template-language review flags, InfoPath forms, IRM-enabled lists, large-site/list/view/file-volume risks (large lists/views, checked-out files, high file-version counts, large Excel files), audience-targeted list items, site notebooks and the customized profile page of a My Site host, managed metadata columns and the term sets they use, external lists and BCS applications, SharePoint alerts (Alert Me subscriptions), site lock state, sandbox solutions, custom master pages, what keeps a site in the classic experience (alternate CSS URL, XSLT list views, Script Editor and Content Editor web parts, opt-outs of the modern list experience, lists forced to classic), event receivers, unique permissions, subsite structure (count and depth)
- Correlation between **farm solutions (WSP)** and the sites that activate their features, including **full-trust code** detection (assemblies deployed to the GAC), CAS policy, deployment reach and features per solution
- The classic **workflow associations** behind the `Workflow2010Count` signal: the workflow, its web and its list or library, and its running instances, with the previous versions that the count leaves out and whose running instances it adds
- The custom **event receivers** behind the `EventReceivers` signal: which assemblies and classes, on how many lists and site collections, and the farm solution that ships each assembly when the WSP packages were inspected
- Optionally (`WebReport.Enabled`), the **webs** of every site collection, one row for each web: its depth and its parent, its template and language, its unique permissions, its lists and libraries and its custom farm features, for a migration that gives every subsite a site of its own
- **Offline WSP inspection**, with no farm: `Get-SPSSolutionPackageInfo` expands WSP files and reads the manifest, the features and the assemblies (strong names, public key tokens, the .NET framework they were built for), to tell custom code from Microsoft code on the assembly and not on the name, and to see the features of a solution that is not deployed; the main scan runs it too, and matches the packages to the farm solutions in the HTML report, when it is given `-ExportSolutionPackage` (it saves the packages of the farm solutions in a temporary folder, reads them and removes the folder as soon as they are read: nothing goes in the reports folder) or `-SolutionPackagePath` (packages that you already have) (see the wiki page "Inspecting WSP packages (offline)")
- A **complexity score and category** per site, plus a **migration wave** proposal (configurable category-to-wave mapping)
- Outputs: a **CSV** (Excel), a **JSON** (automation), a **self-contained HTML report** (summary/risk indicators, alerts, modern experience readiness for the on-premises mode, migration wave plan, a compact site collection table with expandable details, sortable, filterable and searchable; split in several pages above 3,000 site collections), a modular **report-pack JSON set** (sites/auth/workflows/apps/publishing/permissions/IRM-locks/large-content/collaboration/alerts/manifest), where each alert carries a remediation hint from a documented **alert catalog**, plus a dedicated **farm-solution (WSP) CSV/JSON** report and per-list **managed metadata** and **external list** CSV/JSON reports plus farm-level **BCS applications**, **Secure Store applications** and **profile property mappings** CSV/JSON reports and a per-alert **SharePoint alerts** CSV/JSON report

## Quick links

- 📦 [Latest release](https://github.com/luigilink/SPSSiteInventory/releases/latest)
- 📖 [Documentation (Wiki)](https://github.com/luigilink/SPSSiteInventory/wiki)
- 🚀 [Getting Started](https://github.com/luigilink/SPSSiteInventory/wiki/Getting-Started)
- ⚙️ [Configuration reference](https://github.com/luigilink/SPSSiteInventory/wiki/Configuration)
- 🧪 [Lab testing](https://github.com/luigilink/SPSSiteInventory/wiki/Lab-Testing) (test a release on a lab farm)
- 📝 [Changelog](CHANGELOG.md)
- 🔒 [Security policy](SECURITY.md)
- 🤝 [Contributing](.github/CONTRIBUTING.md)

## Requirements

- **Windows PowerShell 5.1** (the SharePoint Server object model requires it; do not use PowerShell 7)
- Run on a **SharePoint farm server**, as the **farm account** (read access to all web applications and the User Profile service), in an elevated session

## Code of conduct

This project adopts the [Contributor Covenant](CODE_OF_CONDUCT.md).

# Release Process

SPSSiteInventory follows [Semantic Versioning](https://semver.org/) and a tag-driven
release flow handled by GitHub Actions.

## Versioning

- **MAJOR** — breaking changes to the settings schema, function signatures or output format.
- **MINOR** — new collectors, signals or capabilities, backward compatible.
- **PATCH** — bug fixes and documentation.

The single source of truth for the version is `ModuleVersion` in
`src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1`.

## Steps

1. Ensure `main` is green (Pester + PSScriptAnalyzer).
2. Bump `ModuleVersion` in the module manifest.
3. Move the relevant `CHANGELOG.md` entries from **Unreleased** into a new version section with the date.
4. Replace `RELEASE-NOTES.md` with the notes of this version only, in the [light format](#release-notes) (this file becomes the GitHub Release body).
5. Commit, open a PR, and merge to `main`.
6. Tag the merge commit `vX.Y.Z` and push the tag:

   ```powershell
   git tag vX.Y.Z
   git push origin vX.Y.Z
   ```

Before step 6, you can test the release on a lab farm: see [Lab testing](Lab-Testing).

## Release notes

`RELEASE-NOTES.md` is published **verbatim** as the body of the GitHub Release. It holds **only** the version that is released (replace the file, never add to it) and it must be readable on its own, since people read it before they upgrade. Since **2.4.0** the notes are **light**: `CHANGELOG.md` keeps the full paragraph of each change and the notes do not repeat it.

| Block | What it holds |
|---|---|
| Summary | Two to four sentences: what the release does, and what a farm will notice at its first run. |
| `### Added`, `### Changed`, `### Fixed` | One bullet for each change, **a few lines at most**: what it does, whether it is on by default, what changes at the first run, a link to its wiki page and the issue numbers. |
| `### Upgrading from X.Y.x` | Kept in full: what to change (usually nothing), what to expect at the first run, the new columns and files. |
| `### What has been tested` | Kept in full: what was tried on a farm, and **what was not**. |
| `### Known issues` | Kept in full, with the issue numbers. |
| `### Not in this release` | Kept in full: what is planned for the next versions, with the issue numbers. |

End the notes with a link to the change log **of the tag** (`https://github.com/luigilink/SPSSiteInventory/blob/vX.Y.Z/CHANGELOG.md`). A relative link does not resolve in the body of a release, so the links to the wiki use its full address too.

## What the automation does

- **Pester workflow** (`pester.yml`) — runs the Pester suite (under both PowerShell 7 and Windows PowerShell 5.1) and PSScriptAnalyzer on every pull request to `main`.
- **Release workflow** (`release.yml`) — on a `v*` tag, zips the contents of `src/` (so the archive extracts straight to `config/`, `Modules/` and the scripts) and publishes a GitHub Release using `RELEASE-NOTES.md` as the body.
- **Wiki workflow** (`wiki.yml`) — on push to `main` that touches `wiki/**`, syncs the `wiki/` folder to the GitHub wiki.

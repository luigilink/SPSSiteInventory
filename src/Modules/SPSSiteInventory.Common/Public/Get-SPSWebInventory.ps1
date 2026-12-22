function Get-SPSWebInventory {
    <#
        .SYNOPSIS
        Lists the webs of a site collection, one row for each web.

        .DESCRIPTION
        The inventory has one row for each site collection, and a subsite only shows as a count and a few
        examples. A migration that gives every subsite a site of its own needs the list of the webs, so this
        function reads every web of the site collection (the root web, its subsites at any depth, and the app
        webs) and returns a row for each.

        A row has the site collection (SiteUrl) and the web (WebUrl and Title). RelativeUrl is the part of its URL
        that is below the root web, for example 'hr/payroll'; Depth is 0 for the root web, 1 for a web directly
        below it, and so on; and ParentWebUrl is the URL of the web that it is in, empty for the root web. An app
        web (IsAppWeb) has none of the three, because its URL is not below the site collection. Template is the
        template and the configuration, such as STS#0, and TemplateLanguageLcid and TemplateLanguageTag the
        language, as in the inventory. HasUniquePermissions says that the web does not inherit its permissions
        (the root web never does). LastModified is the date of the last item changed in the web, as yyyy-MM-dd
        HH:mm:ss. ListCount and LibraryCount count the lists and the document libraries that are not hidden.
        CustomFarmFeatureCount, CustomFarmFeatureSolutions and CustomFarmFeatureNames say which features of the
        custom farm solutions the web activates (the features of the site collection itself are in its
        record). ScanSeconds is the time that it took to read the web.

        A property that cannot be read is left empty ($null) and the row is partial: WebInventoryComplete is
        False and WebInventoryWarnings says why, so an unreadable value is never reported as an empty one (no
        list, no unique permissions, no custom feature). One web that fails gives its row and does not stop the
        others. When the enumeration of the webs stops after some of them, the function returns the rows that it
        read and warns. When no web can be listed at all, as for a site collection that is locked with NoAccess,
        it raises an error: Invoke-SPSWebReport turns it into the row of the site collection (see
        Get-SPSWebFailureRow).

        The size of a web is not read: it would have to be added up from the files of its lists, which costs
        as much as the scan of the site collection. The size of the site collection is in the inventory.

        Needs a site collection that Get-SPSite returned, so the SharePoint commands must be loaded (see
        Import-SPSSharePointCommand), like for Get-SPSSiteCustomization.

        .PARAMETER Site
        The site collection, as Get-SPSite returns it. The function disposes the webs that it opens, not the
        site collection.

        .PARAMETER CustomFeatureId
        Ids of the features of the custom farm solutions (from Get-SPSFarmSolutionMap), without braces.

        .PARAMETER FullTrustFeatureId
        Ids of the features of the full-trust solutions. A web that activates one of them is listed with the
        custom features too.

        .PARAMETER CustomFeatureCatalog
        Optional catalog of the custom features, from Get-SPSCustomFeatureCatalog, that names each one and its
        solution. Without it the rows have the features but no name and no solution.

        .EXAMPLE
        Get-SPSWebInventory -Site (Get-SPSite -Identity 'https://intranet.contoso.com/sites/hr')
    #>
    [CmdletBinding()]
    [OutputType([System.Object[]])]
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
        [AllowNull()]
        [System.Collections.IDictionary]
        $CustomFeatureCatalog = $null
    )

    $siteUrl = [System.String]$Site.Url
    $customFeatureSet = [System.Collections.Generic.HashSet[System.String]]::new(
        [System.String[]]$CustomFeatureId, [System.StringComparer]::OrdinalIgnoreCase)
    $fullTrustFeatureSet = [System.Collections.Generic.HashSet[System.String]]::new(
        [System.String[]]$FullTrustFeatureId, [System.StringComparer]::OrdinalIgnoreCase)
    $readFeature = $customFeatureSet.Count -gt 0 -or $fullTrustFeatureSet.Count -gt 0
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $row = [System.Collections.Generic.List[System.Object]]::new()
    # An error of SharePoint can have line breaks (a site collection locked with NoAccess says "...blocked.", a blank line, then "Please
    # contact the administrator..."): what goes in a cell of the report and in the log is one line.
    $oneLine = {
        param ([System.String]$Text)
        ($Text -replace '\s+', ' ').Trim()
    }

    try {
        $siteWebs = $Site.AllWebs
        if ($null -eq $siteWebs) {
            throw 'The web collection is unavailable.'
        }
        foreach ($web in $siteWebs) {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            $warning = [System.Collections.Generic.List[System.String]]::new()
            $value = @{}
            $webUrl = ''
            $title = $null
            $template = $null
            $languageLcid = $null
            $languageTag = $null
            $hasUniquePermissions = $null
            $lastModified = $null
            $isAppWeb = $null
            $depth = $null
            $relativeUrl = $null
            $parentWebUrl = $null
            $listCount = $null
            $libraryCount = $null
            $featureCount = $null
            $featureSolution = $null
            $featureName = $null

            try {
                # A getter that fails raises: an unreadable property must not look like an empty one.
                foreach ($propertyName in @('Url', 'Title', 'WebTemplate', 'Configuration', 'Language', 'HasUniqueRoleAssignments', 'LastItemModifiedDate')) {
                    try {
                        $value[$propertyName] = Get-SPSPropertyValue -InputObject $web -Name $propertyName
                    }
                    catch {
                        $warning.Add(('{0} could not be read: {1}' -f $propertyName, (& $oneLine $_.Exception.Message)))
                    }
                }

                if ($value.ContainsKey('Url')) {
                    $webUrl = [System.String]$value['Url']
                }
                if ($value.ContainsKey('Title')) {
                    $title = [System.String]$value['Title']
                }
                if ($value.ContainsKey('WebTemplate') -and $value.ContainsKey('Configuration')) {
                    $template = '{0}#{1}' -f $value['WebTemplate'], $value['Configuration']
                }
                if ($value.ContainsKey('Language') -and $null -ne $value['Language']) {
                    $languageLcid = [System.Int32]$value['Language']
                    try {
                        $languageTag = [System.String][System.Globalization.CultureInfo]::GetCultureInfo($languageLcid).Name
                    }
                    catch {
                        $languageTag = ''
                    }
                }
                if ($value.ContainsKey('HasUniqueRoleAssignments')) {
                    $hasUniquePermissions = [System.Boolean]$value['HasUniqueRoleAssignments']
                }
                if ($value.ContainsKey('LastItemModifiedDate')) {
                    $lastModified = ''
                    if ($null -ne $value['LastItemModifiedDate']) {
                        $lastModified = ([System.DateTime]$value['LastItemModifiedDate']).ToString('yyyy-MM-dd HH:mm:ss', $invariant)
                    }
                }

                try {
                    if ($null -ne $web.PSObject.Properties['IsAppWeb']) {
                        $appWebValue = Get-SPSPropertyValue -InputObject $web -Name 'IsAppWeb'
                        if ($null -ne $appWebValue) {
                            $isAppWeb = [System.Boolean]$appWebValue
                        }
                    }
                    if ($null -eq $isAppWeb -and $value.ContainsKey('WebTemplate')) {
                        $isAppWeb = ([System.String]$value['WebTemplate']).Equals('APP', [System.StringComparison]::OrdinalIgnoreCase)
                    }
                }
                catch {
                    $warning.Add(('IsAppWeb could not be read: {0}' -f (& $oneLine $_.Exception.Message)))
                }

                # The URL of an app web is on another host, so it is not below the site collection: it has no depth and no parent.
                if ($isAppWeb -ne $true -and -not [System.String]::IsNullOrEmpty($webUrl)) {
                    $place = Get-SPSWebDepth -SiteUrl $siteUrl -WebUrl $webUrl
                    if ($null -eq $place) {
                        $warning.Add(('The web is not below the site collection {0}.' -f $siteUrl))
                    }
                    else {
                        $depth = [System.Int32]$place.Depth
                        $relativeUrl = [System.String]$place.RelativeUrl
                        $parentWebUrl = ''
                        if ($depth -gt 0) {
                            # A web is in the web whose URL is the one of the web without its last segment.
                            $trimmedUrl = $webUrl.TrimEnd('/')
                            $parentWebUrl = $trimmedUrl.Substring(0, $trimmedUrl.LastIndexOf('/'))
                        }
                    }
                }

                try {
                    $webLists = $web.Lists
                    if ($null -eq $webLists) {
                        throw 'The list collection is unavailable.'
                    }
                    $visibleList = 0
                    $visibleLibrary = 0
                    foreach ($list in $webLists) {
                        if ([System.Boolean](Get-SPSPropertyValue -InputObject $list -Name 'Hidden')) {
                            continue
                        }
                        # What the list is is read as strictly as whether it is hidden: a getter that fails must not make a library count as a list.
                        $baseTemplate = [System.String](Get-SPSPropertyValue -InputObject $list -Name 'BaseTemplate')
                        $baseType = [System.String](Get-SPSPropertyValue -InputObject $list -Name 'BaseType')
                        if ($baseTemplate -eq '101' -or $baseType -eq 'DocumentLibrary') {
                            $visibleLibrary++
                        }
                        else {
                            $visibleList++
                        }
                    }
                    $listCount = $visibleList
                    $libraryCount = $visibleLibrary
                }
                catch {
                    $warning.Add(('The lists and libraries could not be counted: {0}' -f (& $oneLine $_.Exception.Message)))
                }

                if ($readFeature) {
                    try {
                        $webFeatures = $web.Features
                        if ($null -eq $webFeatures) {
                            throw 'The feature collection is unavailable.'
                        }
                        $featureTable = [System.Collections.Generic.Dictionary[System.String, System.Object]]::new([System.StringComparer]::OrdinalIgnoreCase)
                        foreach ($feature in $webFeatures) {
                            $featureId = $feature.DefinitionId.ToString()
                            $isCustomFeature = $customFeatureSet.Contains($featureId)
                            $isFullTrustFeature = $fullTrustFeatureSet.Contains($featureId)
                            if ($isCustomFeature -or $isFullTrustFeature) {
                                Add-SPSCustomFeatureActivation -Table $featureTable -FeatureId $featureId.ToLowerInvariant() -Scope 'Web' -WebUrl $webUrl -IsFullTrust $isFullTrustFeature
                            }
                        }
                        $featureRow = @(ConvertTo-SPSCustomFeatureRow -Table $featureTable -SiteUrl $siteUrl -Catalog $CustomFeatureCatalog)
                        $featureCount = @($featureRow | ForEach-Object { $_.FeatureId } | Sort-Object -Unique).Count
                        $featureSolution = (@($featureRow | ForEach-Object { $_.SolutionName } | Where-Object { $_ } | Sort-Object -Unique) -join '; ')
                        $featureName = (@(
                                foreach ($item in $featureRow) {
                                    $label = if ($item.FeatureTitle) { [System.String]$item.FeatureTitle } elseif ($item.FeatureName) { [System.String]$item.FeatureName } else { [System.String]$item.FeatureId }
                                    if ($item.SolutionName) { '{0} ({1})' -f $label, $item.SolutionName } else { $label }
                                }
                            ) -join '; ')
                    }
                    catch {
                        $featureCount = $null
                        $featureSolution = $null
                        $featureName = $null
                        $warning.Add(('The custom farm features could not be read: {0}' -f (& $oneLine $_.Exception.Message)))
                    }
                }
                else {
                    $featureCount = 0
                    $featureSolution = ''
                    $featureName = ''
                }
            }
            catch {
                $warning.Add(('The web could not be read in full: {0}' -f (& $oneLine $_.Exception.Message)))
            }
            finally {
                try {
                    $web.Dispose()
                }
                catch {
                    $warning.Add(('The web could not be disposed of: {0}' -f (& $oneLine $_.Exception.Message)))
                }
            }

            $watch.Stop()
            $row.Add([PSCustomObject]@{
                    SiteUrl                    = $siteUrl
                    WebUrl                     = $webUrl
                    Title                      = $title
                    RelativeUrl                = $relativeUrl
                    Depth                      = $depth
                    ParentWebUrl               = $parentWebUrl
                    IsAppWeb                   = $isAppWeb
                    Template                   = $template
                    TemplateLanguageLcid       = $languageLcid
                    TemplateLanguageTag        = $languageTag
                    HasUniquePermissions       = $hasUniquePermissions
                    LastModified               = $lastModified
                    ListCount                  = $listCount
                    LibraryCount               = $libraryCount
                    CustomFarmFeatureCount     = $featureCount
                    CustomFarmFeatureSolutions = $featureSolution
                    CustomFarmFeatureNames     = $featureName
                    ScanSeconds                = [System.Math]::Round($watch.Elapsed.TotalSeconds, 2)
                    WebInventoryComplete       = ($warning.Count -eq 0)
                    WebInventoryWarnings       = ($warning.ToArray() -join '; ')
                })
        }
    }
    catch {
        $message = & $oneLine $_.Exception.Message
        # Without a single row, the site collection would look like one without webs: the caller says so in the report.
        if ($row.Count -eq 0) {
            throw $message
        }
        $null = Add-SPSInventoryEvent -Message ("The webs of site collection '{0}' could not be fully listed, {1} web(s) were read: {2}" -f $siteUrl, $row.Count, $message) -Level Warning
    }

    $partialRow = @($row | Where-Object { -not $_.WebInventoryComplete })
    if ($partialRow.Count -gt 0) {
        $null = Add-SPSInventoryEvent -Message ("{0} of the {1} web(s) of site collection '{2}' could not be read in full; WebInventoryWarnings in the web report says why. The first: {3}: {4}" -f $partialRow.Count, $row.Count, $siteUrl, $partialRow[0].WebUrl, $partialRow[0].WebInventoryWarnings) -Level Warning
    }

    return $row.ToArray()
}

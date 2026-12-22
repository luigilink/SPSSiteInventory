function Get-SPSCustomFeatureCatalog {
    <#
        .SYNOPSIS
        Lists the features of the custom farm solutions, with their name, their title and their solution.

        .DESCRIPTION
        A site collection that activates a feature of a custom farm solution is flagged UsesCustomFarmFeature, and
        that says nothing about the feature. The catalog is what names it: for each feature of a custom solution
        of the farm map (IsCustom), it gives the id, the name (the folder of the feature), the title, the scope,
        the farm solution that ships it and whether that solution is full-trust code.

        The farm gives the name and the title (FeatureDetails of Get-SPSFarmSolutionMap). When the packages of the
        solutions were inspected (Get-SPSSolutionPackageInfo), the feature manifest fills what the farm does not
        give: the title when the farm has none (a title that is only a resource reference, such as
        $Resources:Contoso,Title;, is not a title, so it is left out), the name from the folder of the manifest,
        and the scope. The farm decides which solution a feature belongs to.

        The catalog is a hashtable that is keyed by the id of the feature (in lower case, without braces), so it
        can be looked up while a site collection is read. A feature that the farm map does not list under a
        custom solution is not in it.

        Private because it is an implementation detail of the orchestrator.

        .PARAMETER SolutionMap
        The farm-solution map, from Get-SPSFarmSolutionMap.

        .PARAMETER SolutionPackages
        Optional records of the inspected packages, from Get-SPSSolutionPackageInfo.

        .EXAMPLE
        $catalog = Get-SPSCustomFeatureCatalog -SolutionMap $solutionMap -SolutionPackages $packages
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Hashtable])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $SolutionMap,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [System.Object[]]
        $SolutionPackages = @()
    )

    $catalog = @{}
    foreach ($solution in @($SolutionMap | Where-Object { $null -ne $_ -and [System.Boolean]$_.IsCustom })) {
        $detail = @{}
        foreach ($item in @($solution.FeatureDetails | Where-Object { $null -ne $_ -and $_.Id })) {
            $detail[([System.String]$item.Id).Trim()] = $item
        }
        foreach ($featureId in @($solution.FeatureIds)) {
            $id = ([System.String]$featureId).Trim()
            if ([System.String]::IsNullOrWhiteSpace($id) -or $catalog.ContainsKey($id)) {
                continue
            }
            $item = $detail[$id]
            $catalog[$id] = [PSCustomObject]@{
                FeatureId    = $id.ToLowerInvariant()
                FeatureName  = $(if ($null -ne $item) { [System.String]$item.Name } else { '' })
                FeatureTitle = $(if ($null -ne $item) { [System.String]$item.Title } else { '' })
                Scope        = $(if ($null -ne $item) { [System.String]$item.Scope } else { '' })
                SolutionName = [System.String]$solution.SolutionName
                IsFullTrust  = [System.Boolean]$solution.IsFullTrustCode
            }
        }
    }

    foreach ($package in @($SolutionPackages | Where-Object { $null -ne $_ })) {
        foreach ($feature in @($package.Features | Where-Object { $null -ne $_ -and $_.Id })) {
            $entry = $catalog[([System.String]$feature.Id).Trim()]
            if ($null -eq $entry) {
                continue
            }
            $title = ([System.String]$feature.Title).Trim()
            if ([System.String]::IsNullOrWhiteSpace($entry.FeatureTitle) -and $title -and $title -notmatch '^\$Resources:') {
                $entry.FeatureTitle = $title
            }
            if ([System.String]::IsNullOrWhiteSpace($entry.FeatureName) -and $feature.Location) {
                $entry.FeatureName = ([System.String]$feature.Location -split '[\\/]')[0].Trim()
            }
            if ([System.String]::IsNullOrWhiteSpace($entry.Scope) -and $feature.Scope) {
                $entry.Scope = ([System.String]$feature.Scope).Trim()
            }
        }
    }

    return $catalog
}

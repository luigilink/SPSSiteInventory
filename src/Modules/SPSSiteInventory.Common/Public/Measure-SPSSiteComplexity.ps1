function Measure-SPSSiteComplexity {
    <#
        .SYNOPSIS
        Scores a site's migration complexity from its collected signals and a scoring
        configuration, returning a category from 1 (Simple) to 4 (Blocking).

        .DESCRIPTION
        Measure-SPSSiteComplexity is a pure function (no SharePoint calls) so it can be
        unit tested without a farm. It takes the customization signals collected for a
        single site and the Scoring section of the inventory settings, then:

        1. Computes a weighted numeric score from the Weights map. Each weight is
           multiplied by the matching signal value (booleans count as 1 when true). When the
           Caps map gives a cap for a signal, what the signal adds is cut to it: the reason
           then says "(+5, capped from 181.5)", and the score is that of the capped value.
        2. Maps the score to a category using the Thresholds map:
           - score below Moderate            -> category 1 (Simple)
           - score at or above Moderate       -> category 2 (Moderate)
           - score at or above Complex        -> category 3 (Complex)
        3. Applies hard override rules: if any signal listed in BlockingSignals is
           truthy, the category is forced to 4 (Blocking), whatever the score.

        A signal that was not collected (the NotCollectedSignals signal names it, for example because the
        operator skipped its collector) is not at 0: nobody looked. It adds nothing to the score and it cannot
        block, and when it has a weight or is a blocking signal the reasons say so ("not collected: FileVersionCount
        (not scored)"), so that the score and the category are not read as if the signal had been checked.

        Returns a PSCustomObject with Score, Category (1-4), CategoryName and Reasons
        (the human-readable drivers that pushed the site up).

        The target mode changes the words, not the arithmetic. By default (SharePointOnline) the
        categories are called Simple, Moderate, Complex and Blocking; with SharePointOnPrem they
        are called Modern-ready, Light remediation, Rebuild (SPFx) and Blocked. The score and
        the category number are the same in both modes: what counts as a weight or as a blocker
        is the Scoring section, which the preset of each mode ships.

        .PARAMETER Signals
        Hashtable of signals collected for the site (for example by
        Get-SPSSiteCustomization). Missing keys are treated as 0 / $false.

        .PARAMETER Scoring
        The Scoring hashtable from the inventory settings (Weights, Thresholds,
        BlockingSignals and the optional Caps). See inventory-settings.example.psd1. A cap
        that is not valid, or that names a signal without a weight, throws.

        .PARAMETER TargetMode
        SharePointOnline (the default) or SharePointOnPrem. It only chooses the names of the
        categories. Any other value is rejected.

        .EXAMPLE
        $signals = @{ Workflow2010Count = 2; Workflow2013Count = 1; SandboxSolutions = 1 }
        Measure-SPSSiteComplexity -Signals $signals -Scoring $settings.Scoring
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCustomObject])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]
        $Signals,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]
        $Scoring,

        [Parameter()]
        [System.String]
        $TargetMode = 'SharePointOnline'
    )

    $categoryNames = (Get-SPSTargetProfile -TargetMode $TargetMode).CategoryName

    $weights = if ($Scoring['Weights']) { $Scoring['Weights'] } else { @{} }
    $thresholds = if ($Scoring['Thresholds']) { $Scoring['Thresholds'] } else { @{} }
    $blockingSignals = if ($Scoring['BlockingSignals']) { @($Scoring['BlockingSignals']) } else { @() }
    $caps = Get-SPSScoringCap -Scoring $Scoring

    $moderateThreshold = if ($null -ne $thresholds['Moderate']) { [double]$thresholds['Moderate'] } else { 1 }
    $complexThreshold = if ($null -ne $thresholds['Complex']) { [double]$thresholds['Complex'] } else { 6 }

    $reasons = [System.Collections.Generic.List[string]]::new()

    # 1. Weighted numeric score.
    $score = 0.0
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    foreach ($signalName in $weights.Keys) {
        $weight = [double]$weights[$signalName]
        $value = ConvertTo-SPSSignalNumber -Value $Signals[$signalName]
        if ($value -ne 0 -and $weight -ne 0) {
            $contribution = $weight * $value
            $cappedFrom = ''
            if ($caps.ContainsKey($signalName) -and $contribution -gt $caps[$signalName]) {
                $cappedFrom = [string]::Format($invariant, ', capped from {0}', [math]::Round($contribution, 2))
                $contribution = $caps[$signalName]
            }
            $score += $contribution
            # Invariant culture: the reasons are written to the reports and must not depend on the server.
            $reasons.Add([string]::Format($invariant, '{0}={1} (+{2}{3})', $signalName, $value, [math]::Round($contribution, 2), $cappedFrom))
        }
    }

    # 2. Map score to a base category.
    $category = 1
    if ($score -ge $moderateThreshold) { $category = 2 }
    if ($score -ge $complexThreshold) { $category = 3 }

    # 3. Hard blocking overrides.
    $isBlocked = $false
    foreach ($signalName in $blockingSignals) {
        if ((ConvertTo-SPSSignalNumber -Value $Signals[$signalName]) -gt 0) {
            $isBlocked = $true
            $reasons.Add(("blocking: {0}" -f $signalName))
        }
    }
    if ($isBlocked) { $category = 4 }

    # A signal that was not collected is neither 0 nor blocking: the reasons say that the score does not count it.
    foreach ($signalName in @(Get-SPSNotCollectedSignalName -Value $Signals['NotCollectedSignals'])) {
        if ($blockingSignals -contains $signalName -or ($weights.Contains($signalName) -and [double]$weights[$signalName] -ne 0)) {
            $reasons.Add(('not collected: {0} (not scored)' -f $signalName))
        }
    }

    return [PSCustomObject]@{
        Score        = [math]::Round($score, 2)
        Category     = $category
        CategoryName = $categoryNames[$category]
        Reasons      = $reasons.ToArray()
    }
}

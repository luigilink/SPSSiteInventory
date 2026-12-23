function Get-SPSWorkflowManagerSignalName {
    <#
        .SYNOPSIS
        Names the signals of the SharePoint 2013 workflows, which come from Workflow Manager.

        .DESCRIPTION
        Workflow2013Count and Workflow2013RunningInstanceCount are read through Workflow Manager, the platform that
        runs the SharePoint 2013 workflows. When it is not connected to the web application of a site collection, or
        cannot be reached, nobody can read them: Get-SPSSiteCustomization does not collect them (they are empty and
        named by NotCollectedSignals, and not 0), which a 0 would otherwise hide.

        The operator cannot skip these signals (they are not in Collectors.Exclude), so a site collection that has one
        of them in NotCollectedSignals always has a source that could not be read, and the remedy is not a setting: it
        is the connection to Workflow Manager, or its instance API when only Workflow2013RunningInstanceCount is not
        collected. The collection of the signals, the log of the assessment and the reports share this list so that
        they say it the same way.

        Private because it is an implementation detail of the collection of the signals and of the reports.

        .EXAMPLE
        Get-SPSWorkflowManagerSignalName
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param ()

    'Workflow2013Count'
    'Workflow2013RunningInstanceCount'
}

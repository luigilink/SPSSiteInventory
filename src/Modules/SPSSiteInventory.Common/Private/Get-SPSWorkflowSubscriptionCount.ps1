function Get-SPSWorkflowSubscriptionCount {
    <#
        .SYNOPSIS
        Counts the Workflow Manager subscriptions of a web, or says that Workflow Manager is not connected.

        .DESCRIPTION
        Returns $null only when Workflow Manager is not connected to the web application of the web (IsConnected is
        false). A Workflow Manager that cannot be checked (the manager cannot be created, or IsConnected cannot be
        read) or read raises, because nobody knows then whether it is connected: Get-SPSSiteCustomization makes it a
        warning and a partial assessment, and does not take it for a farm that has no Workflow Manager.

        Private because it is an implementation detail of the collection of the signals.

        .PARAMETER Web
        The web whose subscriptions are counted.

        .PARAMETER WorkflowManager
        The WorkflowServicesManager of the web. It is created from the web when it is not given.
    #>
    [CmdletBinding()]
    [OutputType([System.Nullable[int]])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Object]
        $Web,

        [Parameter()]
        [AllowNull()]
        [System.Object]
        $WorkflowManager = $null
    )

    $workflowManager = $WorkflowManager
    if ($null -eq $workflowManager) {
        $workflowManager = [Microsoft.SharePoint.WorkflowServices.WorkflowServicesManager]::new($Web)
    }

    # PowerShell gives $null, and not an error, for a property whose getter throws: only $false says that Workflow
    # Manager is not connected.
    $isConnected = $workflowManager.IsConnected
    if ($null -eq $isConnected) {
        throw 'Workflow Manager did not say whether it is connected: its IsConnected property could not be read.'
    }

    if (-not [bool]$isConnected) {
        return $null
    }

    $subscriptions = $workflowManager.GetWorkflowSubscriptionService().EnumerateSubscriptions()
    return @($subscriptions).Count
}

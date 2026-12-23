# A Workflow Manager that is not connected gives no count, and one that cannot be checked or read raises: nobody knows then whether it is
# connected, so it must not be taken for a farm that has none. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force
}

Describe 'Get-SPSWorkflowSubscriptionCount' {
    It 'returns null when Workflow Manager is not connected' {
        $result = InModuleScope SPSSiteInventory.Common {
            $manager = [PSCustomObject]@{ IsConnected = $false }

            Get-SPSWorkflowSubscriptionCount -Web ([PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team' }) -WorkflowManager $manager
        }

        $result | Should -BeNullOrEmpty
    }

    It 'counts the subscriptions of a connected Workflow Manager' {
        $result = InModuleScope SPSSiteInventory.Common {
            $subscriptionService = [PSCustomObject]@{}
            $subscriptionService | Add-Member -MemberType ScriptMethod -Name EnumerateSubscriptions -Value {
                return @([PSCustomObject]@{ Id = [guid]::NewGuid() }, [PSCustomObject]@{ Id = [guid]::NewGuid() }, [PSCustomObject]@{ Id = [guid]::NewGuid() })
            }
            $manager = [PSCustomObject]@{ IsConnected = $true }
            $manager | Add-Member -MemberType ScriptMethod -Name GetWorkflowSubscriptionService -Value { return $subscriptionService }

            Get-SPSWorkflowSubscriptionCount -Web ([PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team' }) -WorkflowManager $manager
        }

        $result | Should -Be 3
    }

    It 'returns 0, and not null, when a connected Workflow Manager has no subscription: none was found' {
        $result = InModuleScope SPSSiteInventory.Common {
            $subscriptionService = [PSCustomObject]@{}
            $subscriptionService | Add-Member -MemberType ScriptMethod -Name EnumerateSubscriptions -Value { return @() }
            $manager = [PSCustomObject]@{ IsConnected = $true }
            $manager | Add-Member -MemberType ScriptMethod -Name GetWorkflowSubscriptionService -Value { return $subscriptionService }

            Get-SPSWorkflowSubscriptionCount -Web ([PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team' }) -WorkflowManager $manager
        }

        $null -eq $result | Should -BeFalse
        $result | Should -Be 0
    }

    It 'raises when it cannot check whether Workflow Manager is connected, and does not say that it is not' {
        InModuleScope SPSSiteInventory.Common {
            # PowerShell reads a property whose getter throws as $null, as it does for IsConnected of a manager that fails.
            $manager = [PSCustomObject]@{}
            $manager | Add-Member -MemberType ScriptProperty -Name IsConnected -Value { throw 'The workflow service cannot be checked' }

            { Get-SPSWorkflowSubscriptionCount -Web ([PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team' }) -WorkflowManager $manager } | Should -Throw '*did not say whether it is connected*'
        }
    }

    It 'raises when the subscriptions of a connected Workflow Manager cannot be read' {
        InModuleScope SPSSiteInventory.Common {
            $subscriptionService = [PSCustomObject]@{}
            $subscriptionService | Add-Member -MemberType ScriptMethod -Name EnumerateSubscriptions -Value { throw 'Attempted to perform an unauthorized operation' }
            $manager = [PSCustomObject]@{ IsConnected = $true }
            $manager | Add-Member -MemberType ScriptMethod -Name GetWorkflowSubscriptionService -Value { return $subscriptionService }

            { Get-SPSWorkflowSubscriptionCount -Web ([PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team' }) -WorkflowManager $manager } | Should -Throw '*unauthorized operation*'
        }
    }

    It 'raises when no manager is given and it cannot be created from the web, whether or not the SharePoint assembly is loaded' {
        InModuleScope SPSSiteInventory.Common {
            { Get-SPSWorkflowSubscriptionCount -Web ([PSCustomObject]@{ Url = 'https://intranet.contoso.com/sites/team' }) } | Should -Throw
        }
    }
}

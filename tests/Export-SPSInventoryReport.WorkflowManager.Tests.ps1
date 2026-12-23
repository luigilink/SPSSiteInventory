# The report pack and the HTML report say that Workflow Manager could not be read: the SharePoint 2013 workflow signals are empty and named,
# the manifest counts the site collections, and the summary of the HTML report says what it means and what to do. No farm is needed.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    function New-Site {
        param ([string]$Name, [string]$NotCollected = '', $Workflow2013Count = 0, $Workflow2013RunningInstanceCount = 0, [string]$InventoryScope = 'SiteCollection')
        [PSCustomObject]([ordered]@{
                InventoryScope = $InventoryScope; Url = "https://intranet/sites/$Name"; Title = $Name; WebApp = 'Intranet'; WebAppUrl = 'https://intranet'
                AssessmentStatus = 'Complete'; Category = 1; CategoryName = 'Simple'; Score = 0; Wave = 1; WaveName = 'Quick wins'
                SizeGB = 1; Template = 'STS#0'; Reasons = ''; NotCollectedSignals = $NotCollected
                Workflow2013Count = $Workflow2013Count; Workflow2013RunningInstanceCount = $Workflow2013RunningInstanceCount
            })
    }

    $script:Both = 'Workflow2013Count; Workflow2013RunningInstanceCount'

    # The boxes of the summary about Workflow Manager, and the one about the collectors that the operator skipped.
    function Get-WorkflowManagerBox {
        param ([string]$Html)
        [regex]::Match($Html, '<div class="summary-total"><strong>\d+</strong> site collection\(s\) could not read Workflow Manager.*?</div>').Value
    }
    function Get-WorkflowInstanceBox {
        param ([string]$Html)
        [regex]::Match($Html, '<div class="summary-total"><strong>\d+</strong> site collection\(s\) read their SharePoint 2013 workflows, but could not count their running instances.*?</div>').Value
    }
    function Get-SkippedBox {
        param ([string]$Html)
        [regex]::Match($Html, '<div class="summary-total"><strong>\d+</strong> site collection\(s\) did not collect some signals.*?</div>').Value
    }
    function Get-UnknownLine {
        param ([string]$Html)
        [regex]::Match($Html, '<p class="risk-none">Not collected, so not known: ([^<]+)\.</p>').Groups[1].Value
    }
}

Describe 'Export-SPSInventoryReport and a Workflow Manager that could not be read' {
    It 'writes empty counts and not 0 in the CSV and the JSON, and counts in the manifest the site collections that could not read Workflow Manager' {
        $sites = @(
            (New-Site -Name 'unread' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'running' -NotCollected 'Workflow2013RunningInstanceCount' -Workflow2013Count 3 -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'read' -Workflow2013Count 0 -Workflow2013RunningInstanceCount 0)
        )

        $output = Export-SPSInventoryReport -InputObject $sites -OutputFolder (Join-Path $TestDrive 'a') -BaseName 'Wm'

        $csv = @(Import-Csv -Path $output.CsvPath)
        $csv[0].Workflow2013Count | Should -Be ''
        $csv[0].Workflow2013RunningInstanceCount | Should -Be ''
        $csv[0].NotCollectedSignals | Should -Be $script:Both
        $csv[1].Workflow2013Count | Should -Be '3'
        $csv[1].Workflow2013RunningInstanceCount | Should -Be ''
        $csv[2].Workflow2013Count | Should -Be '0'
        $csv[2].Workflow2013RunningInstanceCount | Should -Be '0'
        $json = Get-Content -Path $output.JsonPath -Raw | ConvertFrom-Json
        $json[0].Workflow2013Count | Should -BeNullOrEmpty
        $json[2].Workflow2013Count | Should -Be 0
        (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Summary.WorkflowManagerUnreadSiteCount | Should -Be 1 -Because 'the site collection that only lacks the running instances did read Workflow Manager'
    }

    It 'does not count in the manifest a site collection that only lacks the running instances, because their API is not available' {
        $sites = @((New-Site -Name 'running' -NotCollected 'Workflow2013RunningInstanceCount' -Workflow2013Count 3 -Workflow2013RunningInstanceCount $null))

        $output = Export-SPSInventoryReport -InputObject $sites -OutputFolder (Join-Path $TestDrive 'r') -BaseName 'Wm'

        (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Summary.WorkflowManagerUnreadSiteCount | Should -Be 0
    }

    It 'names the signals that were not collected in the workflow dataset, which holds them' {
        $sites = @(
            (New-Site -Name 'unread' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'read' -Workflow2013Count 0 -Workflow2013RunningInstanceCount 0)
        )

        $output = Export-SPSInventoryReport -InputObject $sites -OutputFolder (Join-Path $TestDrive 'w') -BaseName 'Wm'

        $rows = Get-Content -Path $output.WorkflowsJsonPath -Raw | ConvertFrom-Json
        $rows[0].NotCollectedSignals | Should -Be $script:Both
        $rows[0].Workflow2013Count | Should -BeNullOrEmpty
        $rows[0].Workflow2013RunningInstanceCount | Should -BeNullOrEmpty
        $rows[1].NotCollectedSignals | Should -Be ''
        $rows[1].Workflow2013Count | Should -Be 0
    }

    It 'counts 0 in the manifest when every signal was collected, also for records that have no NotCollectedSignals column' {
        $old = New-Site -Name 'old'
        $old.PSObject.Properties.Remove('NotCollectedSignals')

        $output = Export-SPSInventoryReport -InputObject @($old, (New-Site -Name 'read')) -OutputFolder (Join-Path $TestDrive 'b') -BaseName 'Wm'

        (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Summary.WorkflowManagerUnreadSiteCount | Should -Be 0
    }

    It 'does not count a signal that the operator skipped, or a web application row' {
        $skipped = New-Site -Name 'skipped' -NotCollected 'FileVersionCount'
        $webApplication = New-Site -Name 'wa' -NotCollected $script:Both -InventoryScope 'WebApplication'

        $output = Export-SPSInventoryReport -InputObject @($skipped, $webApplication) -OutputFolder (Join-Path $TestDrive 'c') -BaseName 'Wm'

        (Get-Content -Path $output.ManifestJsonPath -Raw | ConvertFrom-Json).Summary.WorkflowManagerUnreadSiteCount | Should -Be 0
    }
}

Describe 'ConvertTo-SPSInventoryHtml and a Workflow Manager that could not be read' {
    It 'says how many site collections could not read it, which signals were not collected, what it means and what to do' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'a2' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'b' -NotCollected 'Workflow2013RunningInstanceCount' -Workflow2013Count 2 -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'c')
        )

        $box = Get-WorkflowManagerBox -Html $html

        $box | Should -Match '<strong>2</strong> site collection\(s\) could not read Workflow Manager, so their SharePoint 2013 workflows are not counted'
        $box | Should -Match 'shown as &quot;Not collected&quot; in the detail of the site collection and empty in the CSV and JSON files\): Workflow2013Count \(2\), Workflow2013RunningInstanceCount \(2\)\.'
        $box | Should -Match 'Workflow Manager is not connected to their web application, or it cannot be checked or reached, or it refuses the read \(a site collection locked read-only does, and its warning says so\)\.'
        $box | Should -Match 'A 0 would not mean that there is none: nobody could look'
        $box | Should -Match 'Connect the web application to Workflow Manager, or repair the connection, and run the inventory again to count them\.'
    }

    It 'says apart the site collections that read the workflows but not their running instances, with their own cause and remedy' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'b' -NotCollected 'Workflow2013RunningInstanceCount' -Workflow2013Count 2 -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'c' -NotCollected 'Workflow2013RunningInstanceCount' -Workflow2013Count 0 -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'd')
        )

        $instance = Get-WorkflowInstanceBox -Html $html
        $manager = Get-WorkflowManagerBox -Html $html

        $instance | Should -Match '<strong>2</strong> site collection\(s\) read their SharePoint 2013 workflows, but could not count their running instances, because the instance API of Workflow Manager is not available there'
        $instance | Should -Match 'empty in the CSV and JSON files\): Workflow2013RunningInstanceCount \(2\)\.'
        $instance | Should -Match 'A 0 would not mean that none is running: nobody could look'
        $instance | Should -Match 'The count of their workflows is not affected\.'
        $instance | Should -Match 'The connection to Workflow Manager works, so it is not the remedy, and no setting of the inventory is: check the Workflow Manager client and its instance API'
        $instance | Should -Not -Match 'Connect the web application'
        $instance | Should -Not -Match 'Collectors\.Exclude'
        $manager | Should -Match '<strong>1</strong> site collection\(s\) could not read Workflow Manager'
        $manager | Should -Match 'Workflow2013Count \(1\), Workflow2013RunningInstanceCount \(1\)\.'
    }

    It 'has no box about a Workflow Manager that could not be read when only the instance API is not available' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @((New-Site -Name 'b' -NotCollected 'Workflow2013RunningInstanceCount' -Workflow2013Count 2 -Workflow2013RunningInstanceCount $null))

        $html | Should -Not -Match 'could not read Workflow Manager'
        $html | Should -Not -Match 'did not collect some signals'
        Get-WorkflowInstanceBox -Html $html | Should -Not -BeNullOrEmpty
    }

    It 'has no box about the instance API when Workflow Manager could not be read at all' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @((New-Site -Name 'a' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null))

        Get-WorkflowInstanceBox -Html $html | Should -BeNullOrEmpty
        Get-WorkflowManagerBox -Html $html | Should -Not -BeNullOrEmpty
    }

    It 'does not tell to change a setting for it, and does not list its signals in the box of the collectors that the operator skipped' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected 'FileVersionCount; Workflow2013Count' -Workflow2013Count $null)
            (New-Site -Name 'b' -NotCollected 'FileVersionCount' -Workflow2013Count 0)
        )

        $skipped = Get-SkippedBox -Html $html
        $box = Get-WorkflowManagerBox -Html $html

        $skipped | Should -Match '<strong>2</strong> site collection\(s\) did not collect some signals'
        $skipped | Should -Match 'FileVersionCount \(2\)\. A signal that was not collected is not a 0'
        $skipped | Should -Not -Match 'Workflow2013'
        $box | Should -Match '<strong>1</strong> site collection\(s\) could not read Workflow Manager'
        $box | Should -Match 'Workflow2013Count \(1\)\.'
        $box | Should -Not -Match 'Collectors\.Exclude'
        $box | Should -Not -Match 'LightScan'
    }

    It 'has no box about the collectors that the operator skipped when only Workflow Manager could not be read' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @((New-Site -Name 'a' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null))

        $html | Should -Not -Match 'did not collect some signals'
        Get-WorkflowManagerBox -Html $html | Should -Not -BeNullOrEmpty
    }

    It 'says nothing when the signals were collected, whether the column is empty or missing' {
        $old = New-Site -Name 'old'
        $old.PSObject.Properties.Remove('NotCollectedSignals')

        $html = ConvertTo-SPSInventoryHtml -InputObject @($old, (New-Site -Name 'read'))

        $html | Should -Not -Match 'could not read Workflow Manager'
    }

    It 'does not count a web application record' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @((New-Site -Name 'read'), (New-Site -Name 'wa' -NotCollected $script:Both -InventoryScope 'WebApplication'))

        $html | Should -Not -Match 'could not read Workflow Manager'
    }

    It 'does not say that no site collection has running workflows of the 2013 platform, and says that it is not known' {
        $html = ConvertTo-SPSInventoryHtml -InputObject @(
            (New-Site -Name 'a' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null)
            (New-Site -Name 'b' -NotCollected $script:Both -Workflow2013Count $null -Workflow2013RunningInstanceCount $null)
        )

        Get-UnknownLine -Html $html | Should -Match 'running Workflow 2013 \(all 2\)'
        $html | Should -Not -Match '<p class="risk-none">No site collection has: [^<]*running Workflow 2013'
    }
}

# Behavior tests for Get-SPSWebInventory: one row for each web of a site collection, how its depth, its parent, its lists and its custom
# farm features are read, and how a property that cannot be read is told from an empty one. No farm is needed.
#
# A web whose getters fail is a real .NET type: PowerShell turns the exception of a .NET property getter, and of a script property, into $null
# when it reads it directly, and a PSCustomObject cannot raise the error that SharePoint raises.
BeforeAll {
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module -Name (Join-Path $repoRoot 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1') -Force

    if (-not ('SPSWebInventoryTestWeb' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Collections;

public sealed class SPSWebInventoryTestWeb
{
    public string UrlValue = "https://intranet.contoso.com/sites/team";
    public string TitleValue = "Team";
    public string WebTemplateValue = "STS";
    public int ConfigurationValue = 0;
    public uint LanguageValue = 1033;
    public bool UniqueValue = false;
    public DateTime LastItemModifiedDateValue = new DateTime(2026, 3, 4, 5, 6, 7);
    public object ListsValue = new object[0];
    public object FeaturesValue = new object[0];
    // The names of the members that raise an error, separated by semicolons, and the text of the error when it is not "<name> cannot be read.".
    public string Failing = "";
    public string ErrorText = "";
    public int Disposed = 0;

    private void Raise(string name)
    {
        if ((";" + Failing + ";").IndexOf(";" + name + ";", StringComparison.Ordinal) >= 0)
        {
            throw new InvalidOperationException(ErrorText.Length > 0 ? ErrorText : name + " cannot be read.");
        }
    }

    public string Url { get { Raise("Url"); return UrlValue; } }
    public string Title { get { Raise("Title"); return TitleValue; } }
    public string WebTemplate { get { Raise("WebTemplate"); return WebTemplateValue; } }
    public int Configuration { get { Raise("Configuration"); return ConfigurationValue; } }
    public uint Language { get { Raise("Language"); return LanguageValue; } }
    public bool HasUniqueRoleAssignments { get { Raise("HasUniqueRoleAssignments"); return UniqueValue; } }
    public DateTime LastItemModifiedDate { get { Raise("LastItemModifiedDate"); return LastItemModifiedDateValue; } }
    public bool IsAppWeb { get { Raise("IsAppWeb"); return false; } }
    public object Lists { get { Raise("Lists"); return ListsValue; } }
    public object Features { get { Raise("Features"); return FeaturesValue; } }
    public void Dispose() { Disposed++; Raise("Dispose"); }
}

public sealed class SPSWebInventoryTestList
{
    public string TitleValue = "List";
    public string BaseTypeValue = "GenericList";
    public string BaseTemplateValue = "100";
    public bool HiddenValue = false;
    public bool HiddenFails = false;
    public bool BaseTypeFails = false;
    public bool BaseTemplateFails = false;

    public string Title { get { return TitleValue; } }
    public string BaseType { get { if (BaseTypeFails) { throw new InvalidOperationException("BaseType cannot be read."); } return BaseTypeValue; } }
    public string BaseTemplate { get { if (BaseTemplateFails) { throw new InvalidOperationException("BaseTemplate cannot be read."); } return BaseTemplateValue; } }
    public bool Hidden { get { if (HiddenFails) { throw new InvalidOperationException("Hidden cannot be read."); } return HiddenValue; } }
}

// The web collection of a site collection, whose enumeration raises an error before the item with the index FailAt.
public sealed class SPSWebInventoryTestWebCollection : IEnumerable
{
    public object[] Item = new object[0];
    public int FailAt = -1;
    public string ErrorText = "The web collection stopped.";

    public IEnumerator GetEnumerator()
    {
        for (int index = 0; index < Item.Length; index++)
        {
            if (index == FailAt) { throw new InvalidOperationException(ErrorText); }
            yield return Item[index];
        }
    }
}
'@
    }

    $script:SiteUrl = 'https://intranet.contoso.com/sites/team'
    $script:HomePage = '1111aaaa-1111-1111-1111-1111bbbb1111'
    $script:Members = '2222aaaa-bbbb-cccc-dddd-22222222eeee'
    $script:Timer = '33333333-3333-3333-3333-333333333333'
    $script:Other = '99999999-9999-9999-9999-999999999999'

    function New-TestList {
        param ([string]$Title = 'List', [bool]$Hidden = $false, [string]$BaseType = 'GenericList', [string]$BaseTemplate = '100')
        [PSCustomObject]@{ Title = $Title; Hidden = $Hidden; BaseType = $BaseType; BaseTemplate = $BaseTemplate }
    }

    function New-TestFeature {
        param ([string]$Id)
        [PSCustomObject]@{ DefinitionId = [guid]$Id }
    }

    # A web that is read without a failure. IsAppWeb is left out unless it is given, as a web of a farm that has no apps is.
    function New-TestWeb {
        param (
            [string]$Url = $script:SiteUrl,
            [string]$Title = 'Team',
            [string]$WebTemplate = 'STS',
            [string]$Configuration = '0',
            [int]$Language = 1033,
            [bool]$Unique = $false,
            $LastModified = [datetime]'2026-03-04T05:06:07',
            [object[]]$List = @(),
            [string[]]$Feature = @(),
            $IsAppWeb = $null
        )
        $web = [PSCustomObject]@{
            Url = $Url; Title = $Title; WebTemplate = $WebTemplate; Configuration = $Configuration; Language = $Language
            HasUniqueRoleAssignments = $Unique; LastItemModifiedDate = $LastModified
            Lists = $List; Features = @($Feature | ForEach-Object { New-TestFeature -Id $_ })
        }
        if ($null -ne $IsAppWeb) { $web | Add-Member -NotePropertyName IsAppWeb -NotePropertyValue $IsAppWeb }
        $web | Add-Member -NotePropertyName State -NotePropertyValue ([PSCustomObject]@{ Disposed = 0 })
        $web | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.State.Disposed++ }
        $web
    }

    # A web whose members in Failing (separated by semicolons) raise an error, as the ones of a web that SharePoint cannot read do.
    function New-FailingWeb {
        param ([string]$Failing, [string]$Url = $script:SiteUrl, [string[]]$Feature = @(), [object[]]$List = @())
        $web = [SPSWebInventoryTestWeb]::new()
        $web.UrlValue = $Url
        $web.Failing = $Failing
        $web.ListsValue = @($List)
        $web.FeaturesValue = @($Feature | ForEach-Object { New-TestFeature -Id $_ })
        $web
    }

    function New-TestSite {
        param ([object]$Web = @((New-TestWeb)))
        $site = [PSCustomObject]@{ Url = $script:SiteUrl; AllWebs = $Web; State = [PSCustomObject]@{ Disposed = 0 } }
        $site | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.State.Disposed++ }
        $site
    }

    function New-Catalog {
        $catalog = @{}
        $catalog[$script:HomePage] = [PSCustomObject]@{ FeatureId = $script:HomePage; FeatureName = 'Contoso.HomePage'; FeatureTitle = 'Contoso home page'; Scope = 'Web'; SolutionName = 'contoso.intranet.wsp'; IsFullTrust = $false }
        $catalog[$script:Members] = [PSCustomObject]@{ FeatureId = $script:Members; FeatureName = 'Contoso.Members'; FeatureTitle = ''; Scope = 'Web'; SolutionName = 'contoso.members.wsp'; IsFullTrust = $true }
        $catalog[$script:Timer] = [PSCustomObject]@{ FeatureId = $script:Timer; FeatureName = 'Contoso.Timer'; FeatureTitle = 'Site creation'; Scope = 'Web'; SolutionName = 'contoso.intranet.wsp'; IsFullTrust = $false }
        $catalog
    }
}

Describe 'Get-SPSWebInventory' {
    BeforeEach {
        Mock Add-SPSInventoryEvent -ModuleName SPSSiteInventory.Common { }
    }

    It 'gives one row for each web, the root web included, in the order SharePoint lists them' {
        $webs = @(
            (New-TestWeb -Url $script:SiteUrl -Title 'Team')
            (New-TestWeb -Url ($script:SiteUrl + '/hr') -Title 'HR')
            (New-TestWeb -Url ($script:SiteUrl + '/hr/payroll') -Title 'Payroll')
        )

        $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs))

        $row | Should -HaveCount 3
        @($row | ForEach-Object { $_.WebUrl }) | Should -Be @($script:SiteUrl, ($script:SiteUrl + '/hr'), ($script:SiteUrl + '/hr/payroll'))
        @($row | ForEach-Object { $_.Title }) | Should -Be @('Team', 'HR', 'Payroll')
        foreach ($item in $row) { $item.SiteUrl | Should -Be $script:SiteUrl }
    }

    It 'gives no row for a site collection without a web' {
        @(Get-SPSWebInventory -Site (New-TestSite -Web @())) | Should -HaveCount 0
    }

    It 'has the columns of the web report, in this order' {
        $row = @(Get-SPSWebInventory -Site (New-TestSite))

        @($row[0].PSObject.Properties.Name) | Should -Be @(
            'SiteUrl', 'WebUrl', 'Title', 'RelativeUrl', 'Depth', 'ParentWebUrl', 'IsAppWeb', 'Template',
            'TemplateLanguageLcid', 'TemplateLanguageTag', 'HasUniquePermissions', 'LastModified', 'ListCount',
            'LibraryCount', 'CustomFarmFeatureCount', 'CustomFarmFeatureSolutions', 'CustomFarmFeatureNames',
            'ScanSeconds', 'WebInventoryComplete', 'WebInventoryWarnings'
        )
    }

    Context 'the place of a web in the site collection' {
        It 'gives the root web a depth of 0, no relative URL and no parent' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite))

            $row[0].Depth | Should -Be 0
            $row[0].RelativeUrl | Should -BeExactly ''
            $row[0].ParentWebUrl | Should -BeExactly ''
        }

        It 'gives a subsite its depth, its relative URL and the web that it is in' {
            $webs = @(
                (New-TestWeb -Url $script:SiteUrl)
                (New-TestWeb -Url ($script:SiteUrl + '/hr'))
                (New-TestWeb -Url ($script:SiteUrl + '/hr/payroll/2026'))
            )

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs))

            $row[1].Depth | Should -Be 1
            $row[1].RelativeUrl | Should -Be 'hr'
            $row[1].ParentWebUrl | Should -Be $script:SiteUrl
            $row[2].Depth | Should -Be 3
            $row[2].RelativeUrl | Should -Be 'hr/payroll/2026'
            $row[2].ParentWebUrl | Should -Be ($script:SiteUrl + '/hr/payroll')
        }

        It 'gives the parent of a web whose URL ends with a slash or has a space, as the URL is written' {
            $webs = @(
                (New-TestWeb -Url $script:SiteUrl)
                (New-TestWeb -Url ($script:SiteUrl + '/Human Resources/Pay roll/'))
            )

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs))

            $row[1].Depth | Should -Be 2
            $row[1].ParentWebUrl | Should -Be ($script:SiteUrl + '/Human Resources')
        }

        It 'gives the parent of a subsite of a site collection at the root of the web application' {
            $site = New-TestSite -Web @((New-TestWeb -Url 'https://intranet.contoso.com'), (New-TestWeb -Url 'https://intranet.contoso.com/hr'))
            $site.Url = 'https://intranet.contoso.com'

            $row = @(Get-SPSWebInventory -Site $site)

            $row[1].Depth | Should -Be 1
            $row[1].ParentWebUrl | Should -Be 'https://intranet.contoso.com'
        }

        It 'gives an app web no depth and no parent, because its URL is not below the site collection, and flags it' {
            $webs = @(
                (New-TestWeb -Url $script:SiteUrl -IsAppWeb $false)
                (New-TestWeb -Url 'https://app-1a2b3c.apps.contoso.com/sites/team/MyApp' -IsAppWeb $true -WebTemplate 'APP')
            )

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs))

            $row | Should -HaveCount 2
            $row[0].IsAppWeb | Should -BeFalse
            $row[1].IsAppWeb | Should -BeTrue
            $row[1].Depth | Should -BeNullOrEmpty
            $row[1].RelativeUrl | Should -BeNullOrEmpty
            $row[1].ParentWebUrl | Should -BeNullOrEmpty
            $row[1].WebInventoryComplete | Should -BeTrue
        }

        It 'tells an app web from its template when the web has no IsAppWeb property' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-TestWeb -Url 'https://app-1.apps.contoso.com/MyApp' -WebTemplate 'APP'))))

            $row[0].IsAppWeb | Should -BeTrue
            $row[0].Depth | Should -BeNullOrEmpty
        }

        It 'marks the row partial when a web that is not an app web is not below the site collection' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-TestWeb -Url 'https://other.contoso.com/sites/team/hr'))))

            $row[0].Depth | Should -BeNullOrEmpty
            $row[0].ParentWebUrl | Should -BeNullOrEmpty
            $row[0].WebInventoryComplete | Should -BeFalse
            $row[0].WebInventoryWarnings | Should -Match 'The web is not below the site collection https://intranet.contoso.com/sites/team\.'
        }
    }

    Context 'the properties of a web' {
        It 'gives the template with its configuration, and the language as a number and as a tag' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-TestWeb -WebTemplate 'BLOG' -Configuration '0' -Language 1036))))

            $row[0].Template | Should -Be 'BLOG#0'
            $row[0].TemplateLanguageLcid | Should -Be 1036
            $row[0].TemplateLanguageTag | Should -Be 'fr-FR'
        }

        It 'gives an empty tag for a language that .NET does not know, without calling the row partial' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-TestWeb -Language 99999))))

            $row[0].TemplateLanguageLcid | Should -Be 99999
            $row[0].TemplateLanguageTag | Should -BeExactly ''
            $row[0].WebInventoryComplete | Should -BeTrue
        }

        It 'says whether the web has unique permissions' {
            $webs = @((New-TestWeb -Url $script:SiteUrl -Unique $true), (New-TestWeb -Url ($script:SiteUrl + '/a') -Unique $false), (New-TestWeb -Url ($script:SiteUrl + '/b') -Unique $true))

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs))

            @($row | ForEach-Object { $_.HasUniquePermissions }) | Should -Be @($true, $false, $true)
            $row[1].HasUniquePermissions | Should -BeOfType [bool]
        }

        It 'writes the date of the last item with the invariant culture, and an empty text when the web has none' {
            $webs = @(
                (New-TestWeb -Url $script:SiteUrl -LastModified ([datetime]'2026-03-04T05:06:07'))
                (New-TestWeb -Url ($script:SiteUrl + '/a') -LastModified $null)
            )

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs))

            $row[0].LastModified | Should -BeExactly '2026-03-04 05:06:07'
            $row[1].LastModified | Should -BeExactly ''
            $row[1].WebInventoryComplete | Should -BeTrue
        }

        It 'counts the lists and the libraries that are not hidden, a library by its base type or by its base template' {
            $list = @(
                (New-TestList -Title 'Tasks')
                (New-TestList -Title 'Calendar')
                (New-TestList -Title 'Documents' -BaseType 'DocumentLibrary' -BaseTemplate '101')
                (New-TestList -Title 'Pictures' -BaseType 'DocumentLibrary' -BaseTemplate '109')
                (New-TestList -Title 'Fake library' -BaseType 'GenericList' -BaseTemplate '101')
                (New-TestList -Title 'User Information List' -Hidden $true)
                (New-TestList -Title 'Hidden library' -Hidden $true -BaseType 'DocumentLibrary' -BaseTemplate '101')
            )

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-TestWeb -List $list))))

            $row[0].ListCount | Should -Be 2
            $row[0].LibraryCount | Should -Be 3
        }

        It 'gives 0 for a web without a list, which is not a web whose lists could not be read' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-TestWeb -List @()))))

            $row[0].ListCount | Should -Be 0
            $row[0].LibraryCount | Should -Be 0
            $row[0].WebInventoryComplete | Should -BeTrue
        }

        It 'times the read of each web, in seconds' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite))

            $row[0].ScanSeconds | Should -BeOfType [double]
            $row[0].ScanSeconds | Should -BeGreaterOrEqual 0
            $row[0].ScanSeconds | Should -BeLessThan 60
        }
    }

    Context 'the custom farm features of a web' {
        It 'lists the features of the custom solutions that the web activates, with their title and their solution, each solution once' {
            $webs = @(
                (New-TestWeb -Url $script:SiteUrl -Feature @($script:Members, $script:Other, $script:Timer, $script:HomePage))
                (New-TestWeb -Url ($script:SiteUrl + '/a') -Feature @($script:Other))
            )

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs) -CustomFeatureId @($script:HomePage, $script:Members, $script:Timer) -CustomFeatureCatalog (New-Catalog))

            $row[0].CustomFarmFeatureCount | Should -Be 3
            $row[0].CustomFarmFeatureSolutions | Should -Be 'contoso.intranet.wsp; contoso.members.wsp'
            $row[0].CustomFarmFeatureNames | Should -Be 'Contoso home page (contoso.intranet.wsp); Site creation (contoso.intranet.wsp); Contoso.Members (contoso.members.wsp)'
            $row[1].CustomFarmFeatureCount | Should -Be 0
            $row[1].CustomFarmFeatureSolutions | Should -BeExactly ''
            $row[1].CustomFarmFeatureNames | Should -BeExactly ''
        }

        It 'lists a feature of a full-trust solution too' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-TestWeb -Feature @($script:Members)))) -FullTrustFeatureId @($script:Members) -CustomFeatureCatalog (New-Catalog))

            $row[0].CustomFarmFeatureCount | Should -Be 1
            $row[0].CustomFarmFeatureNames | Should -Be 'Contoso.Members (contoso.members.wsp)'
        }

        It 'names a feature by its id when there is no catalog, whatever the case of the ids' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-TestWeb -Feature @($script:HomePage)))) -CustomFeatureId @($script:HomePage.ToUpperInvariant()))

            $row[0].CustomFarmFeatureCount | Should -Be 1
            $row[0].CustomFarmFeatureSolutions | Should -BeExactly ''
            $row[0].CustomFarmFeatureNames | Should -Be $script:HomePage
        }

        It 'does not read the features of the webs when the farm has no custom feature' {
            $web = New-FailingWeb -Failing 'Features' -Feature @($script:HomePage)

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @($web)))

            $row[0].CustomFarmFeatureCount | Should -Be 0
            $row[0].CustomFarmFeatureSolutions | Should -BeExactly ''
            $row[0].WebInventoryComplete | Should -BeTrue
        }

        It 'leaves the features empty and marks the row partial when they cannot be read, and goes on with the other webs' {
            $webs = @(
                (New-FailingWeb -Failing 'Features' -Url $script:SiteUrl)
                (New-TestWeb -Url ($script:SiteUrl + '/a') -Feature @($script:HomePage))
            )

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs) -CustomFeatureId @($script:HomePage) -CustomFeatureCatalog (New-Catalog))

            $row | Should -HaveCount 2
            $row[0].CustomFarmFeatureCount | Should -BeNullOrEmpty
            $row[0].CustomFarmFeatureSolutions | Should -BeNullOrEmpty
            $row[0].CustomFarmFeatureNames | Should -BeNullOrEmpty
            $row[0].WebInventoryComplete | Should -BeFalse
            $row[0].WebInventoryWarnings | Should -Match 'The custom farm features could not be read: The feature collection is unavailable\.'
            $row[1].CustomFarmFeatureCount | Should -Be 1
            $row[1].WebInventoryComplete | Should -BeTrue
        }
    }

    Context 'a web that cannot be read in full' {
        It 'leaves an unreadable property empty, says so in its row and goes on with the other properties and the other webs' {
            $webs = @(
                (New-TestWeb -Url $script:SiteUrl -Title 'Team')
                (New-FailingWeb -Failing 'Title;HasUniqueRoleAssignments' -Url ($script:SiteUrl + '/hr'))
                (New-TestWeb -Url ($script:SiteUrl + '/it') -Title 'IT')
            )

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web $webs))

            $row | Should -HaveCount 3
            $row[1].WebUrl | Should -Be ($script:SiteUrl + '/hr')
            $row[1].Title | Should -BeNullOrEmpty
            $row[1].Title | Should -Not -BeExactly ''
            $row[1].HasUniquePermissions | Should -BeNullOrEmpty
            $row[1].Template | Should -Be 'STS#0'
            $row[1].ListCount | Should -Be 0
            $row[1].WebInventoryComplete | Should -BeFalse
            $row[1].WebInventoryWarnings | Should -Be 'Title could not be read: Title cannot be read.; HasUniqueRoleAssignments could not be read: HasUniqueRoleAssignments cannot be read.'
            $row[0].WebInventoryComplete | Should -BeTrue
            $row[0].WebInventoryWarnings | Should -BeExactly ''
            $row[2].Title | Should -Be 'IT'
            $row[2].WebInventoryComplete | Should -BeTrue
        }

        It 'does not give a template when the configuration cannot be read, and does not take it for an empty one' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-FailingWeb -Failing 'Configuration'))))

            $row[0].Template | Should -BeNullOrEmpty
            $row[0].WebInventoryWarnings | Should -Match 'Configuration could not be read'
        }

        It 'gives no language when it cannot be read' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-FailingWeb -Failing 'Language'))))

            $row[0].TemplateLanguageLcid | Should -BeNullOrEmpty
            $row[0].TemplateLanguageTag | Should -BeNullOrEmpty
            $row[0].WebInventoryWarnings | Should -Match 'Language could not be read'
        }

        It 'gives no date when it cannot be read, which is not the empty text of a web without items' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-FailingWeb -Failing 'LastItemModifiedDate'))))

            $row[0].LastModified | Should -BeNullOrEmpty
            $row[0].LastModified | Should -Not -BeExactly ''
            $row[0].WebInventoryComplete | Should -BeFalse
        }

        It 'gives no URL and no place when the URL cannot be read, and still gives the row' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-FailingWeb -Failing 'Url'))))

            $row | Should -HaveCount 1
            $row[0].WebUrl | Should -BeExactly ''
            $row[0].Depth | Should -BeNullOrEmpty
            $row[0].WebInventoryComplete | Should -BeFalse
            $row[0].WebInventoryWarnings | Should -Match 'Url could not be read'
        }

        It 'gives no app web flag when it cannot be read, and goes on with the place of the web' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-FailingWeb -Failing 'IsAppWeb'))))

            $row[0].IsAppWeb | Should -BeNullOrEmpty
            $row[0].Depth | Should -Be 0
            $row[0].WebInventoryWarnings | Should -Match 'IsAppWeb could not be read'
        }

        It 'gives no count when the lists cannot be read, and not 0' {
            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-FailingWeb -Failing 'Lists'))))

            $row[0].ListCount | Should -BeNullOrEmpty
            $row[0].LibraryCount | Should -BeNullOrEmpty
            $row[0].WebInventoryComplete | Should -BeFalse
            $row[0].WebInventoryWarnings | Should -Match 'The lists and libraries could not be counted: The list collection is unavailable\.'
        }

        It 'gives no count when one list cannot say whether it is hidden' {
            $broken = [SPSWebInventoryTestList]::new()
            $broken.HiddenFails = $true

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-FailingWeb -Failing '' -List @((New-TestList), $broken)))))

            $row[0].ListCount | Should -BeNullOrEmpty
            $row[0].LibraryCount | Should -BeNullOrEmpty
            $row[0].WebInventoryComplete | Should -BeFalse
            $row[0].WebInventoryWarnings | Should -Match 'The lists and libraries could not be counted: Hidden cannot be read\.'
        }

        It 'gives no count when one list cannot say what it is, which would count a library as a list' -ForEach @(
            @{ Failing = 'BaseType'; Message = 'BaseType cannot be read\.' }
            @{ Failing = 'BaseTemplate'; Message = 'BaseTemplate cannot be read\.' }
        ) {
            $picture = [SPSWebInventoryTestList]::new()
            $picture.BaseTemplateValue = '109'
            $picture.BaseTypeValue = 'DocumentLibrary'
            $picture.BaseTypeFails = $Failing -eq 'BaseType'
            $picture.BaseTemplateFails = $Failing -eq 'BaseTemplate'

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @((New-FailingWeb -Failing '' -List @((New-TestList), $picture)))))

            $row[0].ListCount | Should -BeNullOrEmpty
            $row[0].LibraryCount | Should -BeNullOrEmpty
            $row[0].WebInventoryComplete | Should -BeFalse
            $row[0].WebInventoryWarnings | Should -Match ('The lists and libraries could not be counted: ' + $Message)
        }

        It 'warns once for the site collection, with the number of partial webs and the first one' {
            $webs = @(
                (New-TestWeb -Url $script:SiteUrl)
                (New-FailingWeb -Failing 'Title' -Url ($script:SiteUrl + '/hr'))
                (New-FailingWeb -Failing 'Title' -Url ($script:SiteUrl + '/it'))
            )

            $null = Get-SPSWebInventory -Site (New-TestSite -Web $webs)

            Should -Invoke Add-SPSInventoryEvent -ModuleName SPSSiteInventory.Common -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -cmatch "^2 of the 3 web\(s\) of site collection 'https://intranet\.contoso\.com/sites/team' could not be read in full; WebInventoryWarnings in the web report says why\. The first: https://intranet\.contoso\.com/sites/team/hr: Title could not be read" }
            Should -Invoke Add-SPSInventoryEvent -ModuleName SPSSiteInventory.Common -Times 1 -Exactly
        }

        It 'does not warn when every web is read in full' {
            $null = Get-SPSWebInventory -Site (New-TestSite)

            Should -Invoke Add-SPSInventoryEvent -ModuleName SPSSiteInventory.Common -Times 0 -Exactly
        }

        It 'raises an error, and no warning, when SharePoint gives no web collection, which the caller turns into the row of the site collection' {
            $site = New-TestSite
            $site.AllWebs = $null

            { Get-SPSWebInventory -Site $site } | Should -Throw -ExpectedMessage 'The web collection is unavailable.'

            Should -Invoke Add-SPSInventoryEvent -ModuleName SPSSiteInventory.Common -Times 0 -Exactly
        }

        It 'raises an error, in one line, when the enumeration fails before the first web, as it does for a site collection locked with NoAccess' {
            $collection = [SPSWebInventoryTestWebCollection]::new()
            $collection.Item = @((New-TestWeb -Url $script:SiteUrl))
            $collection.FailAt = 0
            $collection.ErrorText = "Access to this Web site has been blocked.`r`n`r`nPlease contact the administrator to resolve this problem."
            $site = New-TestSite
            $site.AllWebs = $collection

            $message = $null
            try { $null = Get-SPSWebInventory -Site $site } catch { $message = $_.Exception.Message }

            $message | Should -Match 'Access to this Web site has been blocked\. Please contact the administrator to resolve this problem\.'
            $message | Should -Not -Match '[\r\n]'
        }

        It 'keeps the rows that it read, and warns in one line, when the enumeration of the webs stops after some of them' {
            $collection = [SPSWebInventoryTestWebCollection]::new()
            $collection.Item = @((New-TestWeb -Url $script:SiteUrl), (New-TestWeb -Url ($script:SiteUrl + '/a')), (New-TestWeb -Url ($script:SiteUrl + '/b')))
            $collection.FailAt = 2
            $collection.ErrorText = "The web collection stopped.`r`n`r`nTry again later."
            $site = New-TestSite
            $site.AllWebs = $collection

            $row = @(Get-SPSWebInventory -Site $site)

            @($row | ForEach-Object { $_.WebUrl }) | Should -Be @($script:SiteUrl, ($script:SiteUrl + '/a'))
            Should -Invoke Add-SPSInventoryEvent -ModuleName SPSSiteInventory.Common -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -match 'could not be fully listed, 2 web\(s\) were read: .*The web collection stopped\. Try again later\.$' -and $Message -notmatch '[\r\n]' }
        }

        It 'puts the error of a property that cannot be read in one line in the row, as the one of a web locked with NoAccess has line breaks' {
            $web = New-FailingWeb -Failing 'Title'
            $web.ErrorText = "Access to this Web site has been blocked.`r`n`r`nPlease contact the administrator."

            $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @($web)))

            $row[0].WebInventoryWarnings | Should -Be 'Title could not be read: Access to this Web site has been blocked. Please contact the administrator.'
        }
    }

    It 'disposes of every web that it opens, also one that cannot be read, and not of the site collection, which the caller owns' {
        $first = New-TestWeb -Url $script:SiteUrl
        $broken = New-FailingWeb -Failing 'Title;Url;Language' -Url ($script:SiteUrl + '/hr')
        $last = New-TestWeb -Url ($script:SiteUrl + '/it')
        $site = New-TestSite -Web @($first, $broken, $last)

        $null = Get-SPSWebInventory -Site $site

        $first.State.Disposed | Should -Be 1
        $broken.Disposed | Should -Be 1
        $last.State.Disposed | Should -Be 1
        $site.State.Disposed | Should -Be 0
    }

    It 'marks the row partial, and goes on, when a web cannot be disposed of' {
        $web = New-FailingWeb -Failing 'Dispose'

        $row = @(Get-SPSWebInventory -Site (New-TestSite -Web @($web, (New-TestWeb -Url ($script:SiteUrl + '/a')))))

        $row | Should -HaveCount 2
        $row[0].WebInventoryComplete | Should -BeFalse
        $row[0].WebInventoryWarnings | Should -Match 'The web could not be disposed of: .*Dispose cannot be read'
        $row[1].WebInventoryComplete | Should -BeTrue
    }
}

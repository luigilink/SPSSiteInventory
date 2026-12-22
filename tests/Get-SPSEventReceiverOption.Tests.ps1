# Behavior tests for Get-SPSEventReceiverOption and Test-SPSEventReceiverAssemblyIgnored (pure, no farm needed).
BeforeAll {
    $repoRoot   = Split-Path -Path $PSScriptRoot -Parent
    $modulePath = Join-Path -Path $repoRoot -ChildPath 'src/Modules/SPSSiteInventory.Common/SPSSiteInventory.Common.psd1'
    Import-Module -Name $modulePath -Force
    $script:Module = Get-Module -Name SPSSiteInventory.Common

    function Get-Option {
        param ([object]$Settings, [switch]$NoSettings)
        if ($NoSettings) {
            & $script:Module { Get-SPSEventReceiverOption }
        }
        else {
            & $script:Module { param ($Section) Get-SPSEventReceiverOption -Settings $Section } $Settings
        }
    }

    function Test-Ignored {
        param ([AllowNull()][AllowEmptyString()][string]$Assembly, [string[]]$Pattern)
        & $script:Module { param ($Name, $List) Test-SPSEventReceiverAssemblyIgnored -Assembly $Name -Pattern $List } $Assembly $Pattern
    }

    $script:TrendMicro = 'TrendMicro.PortalProtect.hookWCUtility, Version=2.5.0.0, Culture=neutral, PublicKeyToken=3d25d8fff8a3665b'
}

Describe 'Get-SPSEventReceiverOption' {
    It 'ignores nothing by default, when there is no section, an empty one, no value or a null list' {
        foreach ($option in @((Get-Option -NoSettings), (Get-Option -Settings $null), (Get-Option -Settings @{}), (Get-Option -Settings @{ IgnoreAssemblies = $null }), (Get-Option -Settings @{ IgnoreAssemblies = @() }))) {
            $option.IgnoreAssemblies | Should -HaveCount 0
        }
    }

    It 'gives the patterns as written, trimmed, in the order given, without repeats, whatever the case' {
        $option = Get-Option -Settings @{ ignoreassemblies = @(' TrendMicro.PortalProtect.* ', 'Symantec*', 'trendmicro.portalprotect.*', 'Contoso.Agent') }

        $option.IgnoreAssemblies | Should -Be @('TrendMicro.PortalProtect.*', 'Symantec*', 'Contoso.Agent')
    }

    It 'accepts a single name' {
        (Get-Option -Settings @{ IgnoreAssemblies = 'Contoso.Agent' }).IgnoreAssemblies | Should -Be @('Contoso.Agent')
    }

    It 'accepts a pattern that has a wildcard and a name, and a full name with the version and the key' {
        $full = 'Contoso.Agent, Version=1.0.0.0, Culture=neutral, PublicKeyToken=0123456789abcdef'

        (Get-Option -Settings @{ IgnoreAssemblies = @('*Agent', 'A?c', $full) }).IgnoreAssemblies | Should -Be @('*Agent', 'A?c', $full)
    }

    It 'rejects a pattern made only of wildcards, because it would ignore every receiver: <Pattern>' -ForEach @(
        @{ Pattern = '*' }
        @{ Pattern = '**' }
        @{ Pattern = '?*' }
        @{ Pattern = ' * ' }
    ) {
        { Get-Option -Settings @{ IgnoreAssemblies = @('Contoso.Agent', $Pattern) } } | Should -Throw -ExpectedMessage '*EventReceivers.IgnoreAssemblies cannot have *: a pattern made only of wildcards would ignore every event receiver*'
    }

    It 'rejects a pattern that is not valid, saying which one' {
        { Get-Option -Settings @{ IgnoreAssemblies = @('Contoso.[Agent') } } | Should -Throw -ExpectedMessage '*EventReceivers.IgnoreAssemblies has ''Contoso.`[Agent'', which is not a valid pattern*'
    }

    It 'rejects an empty entry, a blank one and an entry that is not text: <Case>' -ForEach @(
        @{ Case = 'empty'; Value = @('Contoso.Agent', '') }
        @{ Case = 'blank'; Value = @('   ') }
        @{ Case = 'a number'; Value = @(12) }
        @{ Case = 'a hashtable'; Value = @(@{ Name = 'x' }) }
    ) {
        { Get-Option -Settings @{ IgnoreAssemblies = $Value } } | Should -Throw -ExpectedMessage '*EventReceivers.IgnoreAssemblies must be a list of assembly names or patterns*'
    }

    It 'rejects a value that is a hashtable or a number, and a key that is not IgnoreAssemblies' {
        { Get-Option -Settings @{ IgnoreAssemblies = @{ Name = 'x' } } } | Should -Throw -ExpectedMessage '*EventReceivers.IgnoreAssemblies must be a list*'
        { Get-Option -Settings @{ IgnoreAssemblies = 5 } } | Should -Throw -ExpectedMessage '*EventReceivers.IgnoreAssemblies must be a list*'
        { Get-Option -Settings @{ IgnoreAssembly = @('x') } } | Should -Throw -ExpectedMessage '*EventReceivers.IgnoreAssembly is not a setting of the EventReceivers section. The only setting is IgnoreAssemblies*'
    }
}

Describe 'Test-SPSEventReceiverAssemblyIgnored' {
    It 'matches the name of the assembly, without its version and its key, whatever the case' {
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('trendmicro.portalprotect.hookwcutility') | Should -BeTrue
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('TrendMicro.PortalProtect.*') | Should -BeTrue
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('*hookWCUtility') | Should -BeTrue
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('Trend?icro.PortalProtect.hookWCUtility') | Should -BeTrue
    }

    It 'matches the full name, so that a pattern can pin the version or the key' {
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('*PublicKeyToken=3d25d8fff8a3665b') | Should -BeTrue
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('TrendMicro.PortalProtect.hookWCUtility, Version=2.5.0.0, *') | Should -BeTrue
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('*Version=3.0.0.0*') | Should -BeFalse
    }

    It 'does not match another assembly, or a part of the name that the pattern does not cover' {
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('TrendMicro') | Should -BeFalse
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('Symantec*', 'Contoso.Agent') | Should -BeFalse
        Test-Ignored -Assembly 'Contoso.Intranet, Version=1.0.0.0, Culture=neutral, PublicKeyToken=null' -Pattern @('TrendMicro.*') | Should -BeFalse
    }

    It 'matches when any of the patterns does' {
        Test-Ignored -Assembly $script:TrendMicro -Pattern @('Symantec*', 'TrendMicro.*') | Should -BeTrue
    }

    It 'ignores nothing when there is no pattern, and never ignores a receiver that has no assembly' {
        Test-Ignored -Assembly $script:TrendMicro -Pattern @() | Should -BeFalse
        Test-Ignored -Assembly $null -Pattern @('*Agent') | Should -BeFalse
        Test-Ignored -Assembly '' -Pattern @('*Agent') | Should -BeFalse
        Test-Ignored -Assembly '   ' -Pattern @('*Agent') | Should -BeFalse
    }

    It 'matches an assembly that has no version and no key' {
        Test-Ignored -Assembly 'Contoso.Agent' -Pattern @('Contoso.Agent') | Should -BeTrue
    }
}

#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Unattended boot mode: the baked settings, node matching, final action, export retry and the wiring in the scripts.

BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    . (Join-Path $script:Root 'src\lib\Beacon.Common.ps1')
    . (Join-Path $script:Root 'src\lib\Beacon.Infrastructure.ps1')
    . (Join-Path $script:Root 'src\lib\Beacon.Results.ps1')
    . (Join-Path $script:Root 'src\lib\Beacon.Unattended.ps1')
    $script:Infra = Get-Content (Join-Path $script:Root 'tests\fixtures\infrastructure.example.json') -Raw | ConvertFrom-Json
}

Describe 'ConvertTo-BeaconMacAddress and ConvertTo-BeaconSubnetMask' {
    It 'normalises MAC address spellings' {
        foreach ($m in '00-00-5e-00-53-11', '00:00:5E:00:53:11', '00005e005311', '0000.5e00.5311') { ConvertTo-BeaconMacAddress $m | Should -Be '00:00:5E:00:53:11' }
        foreach ($b in '', 'nonsense', '00:00:5E') { ConvertTo-BeaconMacAddress $b | Should -Be '' }
    }
    It 'turns a CIDR into a mask' {
        ConvertTo-BeaconSubnetMask '192.0.2.0/24' | Should -Be '255.255.255.0'
        ConvertTo-BeaconSubnetMask '10.0.0.0/22' | Should -Be '255.255.252.0'
        ConvertTo-BeaconSubnetMask '25' | Should -Be '255.255.255.128'
        ConvertTo-BeaconSubnetMask '32' | Should -Be '255.255.255.255'
        foreach ($b in '', 'x', '0', '33', '192.0.2.0') { ConvertTo-BeaconSubnetMask $b | Should -Be '' }
    }
}

Describe 'New-BeaconUnattendedConfig' {
    It 'takes categories, target, nodes and the management network from the infrastructure file' {
        $c = New-BeaconUnattendedConfig -Infrastructure $script:Infra -ExportTarget 'E'
        $c.categories | Should -Be @('1', '2', '4', '5')
        $c.exportTarget | Should -Be 'E:\'
        $c.finalAction | Should -Be 'Shutdown'
        $c.redact | Should -BeFalse
        $c.subnetMask | Should -Be '255.255.255.0'
        $c.gateway | Should -Be '192.0.2.1'
        $c.dnsServers | Should -Be @('192.0.2.4', '192.0.2.5')
        $c.nodes.Count | Should -BeGreaterThan 0
        $c.nodes[0].name | Should -Be 'iic-azl-n01'
        $c.nodes[0].ipAddress | Should -Be '192.0.2.11'
        $c.nodes[0].macAddress | Should -Be '00:00:5E:00:53:11'
        $c.nodes[0].serialNumber | Should -Be 'SERIAL01'
    }
    It 'honours categories, final action and redaction' {
        $c = New-BeaconUnattendedConfig -Infrastructure $script:Infra -Categories @('1,3') -ExportTarget 'https://collector.example.com/beacon' -FinalAction Reboot -Redact
        $c.categories | Should -Be @('1', '3')
        $c.finalAction | Should -Be 'Reboot'
        $c.redact | Should -BeTrue
    }
    It 'refuses category 6 (needs an interactive sign-in) and unknown categories' {
        { New-BeaconUnattendedConfig -Infrastructure $script:Infra -Categories @('1', '6') -ExportTarget 'E' } | Should -Throw '*category 6*'
        { New-BeaconUnattendedConfig -Infrastructure $script:Infra -Categories @('9') -ExportTarget 'E' } | Should -Throw '*not 1-6*'
    }
    It 'refuses an unusable export target, and a URL that would bake in a secret' {
        { New-BeaconUnattendedConfig -Infrastructure $script:Infra -ExportTarget 'nowhere' } | Should -Throw '*export target*'
        { New-BeaconUnattendedConfig -Infrastructure $script:Infra -ExportTarget 'http://collector.example.com/x' } | Should -Throw '*export target*'
        { New-BeaconUnattendedConfig -Infrastructure $script:Infra -ExportTarget 'https://collector.example.com/x?token=abc' } | Should -Throw '*secret*'
        { New-BeaconUnattendedConfig -Infrastructure $script:Infra -ExportTarget 'https://user:pw@collector.example.com/x' } | Should -Throw '*secret*'
    }
    It 'accepts a UNC share' {
        (New-BeaconUnattendedConfig -Infrastructure $script:Infra -ExportTarget '\\files.example.com\beacon').exportTarget | Should -Be '\\files.example.com\beacon'
    }
    It 'fails when the file has no nodes, subnet or gateway' {
        $bare = [pscustomobject]@{ nodes = @(); networking = $script:Infra.networking }
        { New-BeaconUnattendedConfig -Infrastructure $bare -ExportTarget 'E' } | Should -Throw '*nodes*'
        $noNet = [pscustomobject]@{ nodes = $script:Infra.nodes }
        { New-BeaconUnattendedConfig -Infrastructure $noNet -ExportTarget 'E' } | Should -Throw '*subnet*'
    }
    It 'fails for a node that cannot be recognised' {
        $n = [pscustomobject]@{ name = 'x'; management = [pscustomobject]@{ ip_address = '192.0.2.50' } }
        $i = [pscustomobject]@{ nodes = @($n); networking = $script:Infra.networking }
        { New-BeaconUnattendedConfig -Infrastructure $i -ExportTarget 'E' } | Should -Throw '*neither*'
    }
    It 'bakes in no subscription, tenant, resource group or credential' {
        $json = (New-BeaconUnattendedConfig -Infrastructure $script:Infra -ExportTarget 'E') | ConvertTo-Json -Depth 6
        $json | Should -Not -Match '(?i)subscription|tenant|resourceGroup|password|token|secret|[0-9a-f]{8}-[0-9a-f]{4}-'
    }
}

Describe 'Select-BeaconUnattendedNode' {
    BeforeAll { $script:Cfg = New-BeaconUnattendedConfig -Infrastructure $script:Infra -ExportTarget 'E' }
    It 'matches by MAC address in any spelling' {
        $m = Select-BeaconUnattendedNode -Config $script:Cfg -MacAddresses @('AA-BB-CC-DD-EE-FF', '00-00-5e-00-53-11')
        $m.Node.name | Should -Be 'iic-azl-n01'
        $m.MatchedBy | Should -Be 'mac'
    }
    It 'falls back to the serial number' {
        $m = Select-BeaconUnattendedNode -Config $script:Cfg -MacAddresses @('AA-BB-CC-DD-EE-FF') -SerialNumber 'serial01'
        $m.Node.name | Should -Be 'iic-azl-n01'
        $m.MatchedBy | Should -Be 'serial'
    }
    It 'returns nothing for an unknown machine' {
        Select-BeaconUnattendedNode -Config $script:Cfg -MacAddresses @('AA-BB-CC-DD-EE-FF') -SerialNumber 'nope' | Should -BeNullOrEmpty
        Select-BeaconUnattendedNode -Config $script:Cfg | Should -BeNullOrEmpty
    }
}

Describe 'Get-BeaconUnattendedFinalAction' {
    It 'acts only after a successful export' {
        Get-BeaconUnattendedFinalAction -FinalAction Shutdown -ExportOk $true | Should -Be 'Shutdown'
        Get-BeaconUnattendedFinalAction -FinalAction Reboot -ExportOk $true | Should -Be 'Reboot'
        Get-BeaconUnattendedFinalAction -FinalAction None -ExportOk $true | Should -Be 'None'
        Get-BeaconUnattendedFinalAction -FinalAction Shutdown -ExportOk $false | Should -Be 'None'
        Get-BeaconUnattendedFinalAction -FinalAction Reboot -ExportOk $false | Should -Be 'None'
    }
}

Describe 'Invoke-BeaconUnattendedExport' {
    It 'retries until the export works' {
        $script:calls = 0
        $r = Invoke-BeaconUnattendedExport -Files @{ Json = 'a' } -Target 'E' -Attempts 3 -DelaySeconds 0 -Exporter { param($f, $t) $script:calls++; @{ Ok = ($script:calls -ge 2); Kind = 'Drive'; Detail = "try $script:calls" } }
        $r.Ok | Should -BeTrue
        $script:calls | Should -Be 2
    }
    It 'gives up after the attempts and reports the failure' {
        $script:calls = 0
        $r = Invoke-BeaconUnattendedExport -Files @{ Json = 'a' } -Target 'E' -Attempts 3 -DelaySeconds 0 -Exporter { param($f, $t) $script:calls++; @{ Ok = $false; Kind = 'Drive'; Detail = 'path not found' } }
        $r.Ok | Should -BeFalse
        $r.Detail | Should -Be 'path not found'
        $script:calls | Should -Be 3
    }
}

Describe 'wiring' {
    BeforeAll {
        $script:Beacon = Get-Content (Join-Path $script:Root 'src\Start-AzlBeacon.ps1') -Raw
        $script:Build = Get-Content (Join-Path $script:Root 'src\Build-WinPEImage.ps1') -Raw
        $script:Boot = Get-Content (Join-Path $script:Root 'src\Start-NetworkBootstrap.ps1') -Raw
    }
    It 'the menu stays the default: unattended only when the baked file exists and -Interactive is not given' {
        $script:Beacon | Should -Match 'if \(-not \$Interactive\) \{ \$unattendedFile = Get-UnattendedConfigFile'
        $script:Beacon | Should -Match 'config\\unattended\.json'
    }
    It 'Get-UnattendedConfigFile returns empty without the file' {
        . (Join-Path $script:Root 'src\Start-AzlBeacon.ps1')
        Get-UnattendedConfigFile -Path (Join-Path $TestDrive 'missing.json') | Should -Be ''
        Set-Content -Path (Join-Path $TestDrive 'u.json') -Value '{}'
        Get-UnattendedConfigFile -Path (Join-Path $TestDrive 'u.json') | Should -Be (Join-Path $TestDrive 'u.json')
    }
    It 'exports before any shutdown or reboot, and only shuts down when the export worked' {
        $script:Beacon.IndexOf('Invoke-BeaconUnattendedExport') | Should -BeLessThan $script:Beacon.IndexOf('wpeutil.exe shutdown')
        $script:Beacon | Should -Match 'Get-BeaconUnattendedFinalAction -FinalAction \$Config\.finalAction -ExportOk'
    }
    It 'the bootstrap never prompts in unattended mode' {
        $script:Boot | Should -Match '\[switch\]\$NonInteractive'
        $script:Boot | Should -Match 'elseif \(\$NonInteractive\)'
        $script:Boot | Should -Match '\[string\]\$StaticIp'
    }
    It 'the build has the unattended options, validates before mounting, and the library is copied with lib/' {
        foreach ($p in 'Unattended', 'UnattendedCategories', 'UnattendedExportTarget', 'UnattendedFinalAction', 'UnattendedRedact') { $script:Build | Should -Match ('\$' + $p + '\b') }
        $script:Build.IndexOf('New-BeaconUnattendedConfig') | Should -BeLessThan ([regex]::Match($script:Build, '(?m)^Assert-AdkInstalled\s*$').Index)
        $script:Build | Should -Match 'Join-Path \$configDest ''unattended\.json'''
        Test-Path (Join-Path $script:Root 'src\lib\Beacon.Unattended.ps1') | Should -BeTrue
    }
    It 'a build without -Unattended removes a stale unattended.json so the menu stays the default' {
        $script:Build | Should -Match 'Remove-Item -LiteralPath \$unattendedJson'
    }
}

# AzL Beacon - unattended boot mode. The image can carry config\unattended.json (written at build time from the
# infrastructure file); Start-AzlBeacon.ps1 then runs without a console: it picks the node's static address, runs the
# chosen categories, exports the results and only then shuts down or reboots. Without that file the menu stays the default.
# Nothing secret is baked in: no credentials, no Azure subscription/tenant/resource group, no bearer token.
# Needs Beacon.Common.ps1, Beacon.Infrastructure.ps1 and Beacon.Results.ps1. PowerShell 5.1 and 7 compatible. ASCII only.

function ConvertTo-BeaconMacAddress {
    <# '00-00-5e-00-53-11' | '00:00:5E:00:53:11' | '00005E005311' -> '00:00:5E:00:53:11'; '' when not a MAC. Pure. #>
    param([string]$Text)
    $hex = ("$Text" -replace '[:\-\.\s]', '').ToUpperInvariant()
    if ($hex -notmatch '^[0-9A-F]{12}$') { return '' }
    return (($hex -split '(?<=\G.{2})(?=.)') -join ':')
}

function ConvertTo-BeaconSubnetMask {
    <# '192.0.2.0/24' or '24' -> '255.255.255.0'; '' when invalid. Pure. #>
    param([string]$Cidr)
    $bits = "$Cidr"
    if ($bits -match '/(\d{1,2})$') { $bits = $Matches[1] }
    if ($bits -notmatch '^\d{1,2}$') { return '' }
    $n = [int]$bits
    if ($n -lt 1 -or $n -gt 32) { return '' }
    [uint64]$m = 0
    for ($i = 0; $i -lt $n; $i++) { $m = $m + [uint64][math]::Pow(2, 31 - $i) }
    return ('{0}.{1}.{2}.{3}' -f [int](($m -shr 24) -band 255), [int](($m -shr 16) -band 255), [int](($m -shr 8) -band 255), [int]($m -band 255))
}

function Get-BeaconNodeMacAddress {
    <# nodes[].management.mac_address, else the network_adapters[] port with role management. Pure. #>
    param($Node)
    $mac = "$(Get-BeaconInfraValue $Node 'management.mac_address')"
    if ($mac) { return (ConvertTo-BeaconMacAddress $mac) }
    foreach ($a in @(Get-BeaconInfraValue $Node 'network_adapters')) {
        if ($null -eq $a) { continue }
        $roles = @(Get-BeaconInfraValue $a 'roles' | ForEach-Object { "$_".ToLowerInvariant() })
        $amac = "$(Get-BeaconInfraValue $a 'mac_address')"
        if ($roles -contains 'management' -and $amac) { return (ConvertTo-BeaconMacAddress $amac) }
    }
    return ''
}

function New-BeaconUnattendedConfig {
    <#
    Builds the unattended settings from a parsed infrastructure file: the categories to run, the export target, what to do
    after the export, and the nodes list (name, management MAC, serial number, static address) with the management
    network (mask, gateway, DNS). Category 6 (Arc sign-in) needs a person at a device-code prompt and is refused.
    Throws on anything that cannot run without a console. Pure.
    #>
    param(
        [Parameter(Mandatory)] $Infrastructure,
        [string[]]$Categories = @('1', '2', '4', '5'),
        [Parameter(Mandatory)] [string]$ExportTarget,
        [ValidateSet('Shutdown', 'Reboot', 'None')] [string]$FinalAction = 'Shutdown',
        [switch]$Redact
    )
    $cats = @(ConvertTo-StringList $Categories | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    if ($cats.Count -eq 0) { throw 'Unattended categories: none given.' }
    foreach ($c in $cats) {
        if ($c -notmatch '^[1-6]$') { throw "Unattended categories: '$c' is not 1-6." }
        if ($c -eq '6') { throw 'Unattended categories: category 6 (Arc readiness) needs an interactive Azure sign-in and cannot run unattended.' }
    }
    $t = Resolve-ExportTarget -Target $ExportTarget
    if ($t.Kind -eq 'None') { throw "Unattended export target '$ExportTarget': $($t.Error)." }
    if ($t.Kind -eq 'Http' -and $t.Value -match '^https?://[^/]*@|[?&#]') {
        throw 'Unattended export target: a URL with credentials or a query string would bake a secret into the image; use a plain https URL.'
    }
    $mask = ConvertTo-BeaconSubnetMask "$(Get-BeaconInfraValue $Infrastructure 'networking.management.subnet')"
    $gateway = "$(Get-BeaconInfraValue $Infrastructure 'networking.management.gateway')"
    $dns = @(ConvertTo-StringList (Get-BeaconInfraValue $Infrastructure 'networking.management.dns_servers'))
    $nodes = @()
    foreach ($n in @(Get-BeaconInfraValue $Infrastructure 'nodes')) {
        if ($null -eq $n) { continue }
        $ip = Get-BeaconNodeManagementIp -Node $n
        if (-not $ip) { continue }
        $nodes += [pscustomobject][ordered]@{
            name         = "$(Get-BeaconInfraValue $n 'name')"
            macAddress   = (Get-BeaconNodeMacAddress -Node $n)
            serialNumber = "$(Get-BeaconInfraValue $n 'serial_number')".Trim()
            ipAddress    = $ip
        }
    }
    if ($nodes.Count -eq 0) { throw 'Unattended mode needs nodes[] with a management address in the infrastructure file.' }
    if (-not $mask) { throw 'Unattended mode needs networking.management.subnet (CIDR) in the infrastructure file.' }
    if (-not (Test-BeaconIPv4 $gateway)) { throw 'Unattended mode needs networking.management.gateway in the infrastructure file.' }
    foreach ($n in $nodes) {
        if (-not $n.macAddress -and -not $n.serialNumber) {
            throw "Node '$($n.name)' has neither a management MAC address nor a serial number; Beacon could not tell which address is its own."
        }
    }
    return [pscustomobject][ordered]@{
        schema        = 1
        categories    = @($cats)
        exportTarget  = $t.Value
        finalAction   = $FinalAction
        redact        = [bool]$Redact
        subnetMask    = $mask
        gateway       = $gateway
        dnsServers    = @($dns)
        nodes         = @($nodes)
    }
}

function Select-BeaconUnattendedNode {
    <# The nodes[] entry this machine is: a local MAC address match first, then the BIOS serial number. $null when none. Pure. #>
    param([Parameter(Mandatory)] $Config, [string[]]$MacAddresses = @(), [string]$SerialNumber = '')
    $macs = @($MacAddresses | ForEach-Object { ConvertTo-BeaconMacAddress $_ } | Where-Object { $_ })
    foreach ($n in @($Config.nodes)) {
        if ($n.macAddress -and ($macs -contains $n.macAddress)) { return [pscustomobject]@{ Node = $n; MatchedBy = 'mac' } }
    }
    $serial = "$SerialNumber".Trim()
    if ($serial) {
        foreach ($n in @($Config.nodes)) {
            if ($n.serialNumber -and ($n.serialNumber -ieq $serial)) { return [pscustomobject]@{ Node = $n; MatchedBy = 'serial' } }
        }
    }
    return $null
}

function Get-BeaconUnattendedFinalAction {
    <# Shutdown or reboot only after a successful export; a failed export leaves the node up at the prompt so nothing is lost. Pure. #>
    param([string]$FinalAction, [bool]$ExportOk)
    if (-not $ExportOk) { return 'None' }
    if ($FinalAction -in @('Shutdown', 'Reboot')) { return $FinalAction }
    return 'None'
}

function Invoke-BeaconUnattendedExport {
    <# Exports the result files, retrying (the network can still be settling). The exporter is a parameter for tests. #>
    param(
        [Parameter(Mandatory)] [hashtable]$Files,
        [Parameter(Mandatory)] [string]$Target,
        [int]$Attempts = 3,
        [int]$DelaySeconds = 10,
        [scriptblock]$Exporter = { param($f, $t) Export-BeaconResults -Files $f -Target $t }
    )
    $last = @{ Ok = $false; Kind = 'None'; Detail = 'no attempt made' }
    for ($i = 1; $i -le [math]::Max(1, $Attempts); $i++) {
        $last = & $Exporter $Files $Target
        if ($last.Ok) { break }
        if ($i -lt $Attempts -and $DelaySeconds -gt 0) { Start-Sleep -Seconds $DelaySeconds }
    }
    return $last
}

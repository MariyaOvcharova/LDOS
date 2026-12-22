# Shared helpers: SSH from Windows and finding the network / VM addresses.

# Windows OpenSSH refuses a private key that other users can read,
# so only the current user gets access to the key file. Full access (F), not only
# read: OpenTofu must be able to delete / rewrite the file on destroy and apply.
function Protect-Key([string]$Key) {
    icacls $Key /inheritance:r /grant:r "$($env:USERNAME):(F)" | Out-Null
}

function Get-SshOptions([string]$Key) {
    @('-i', $Key, '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=NUL',
      '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=5', '-o', 'LogLevel=ERROR')
}

# The network card the laptop uses for internet right now (Wi-Fi or cable).
# Its description is the name VirtualBox uses for the bridged adapter.
function Get-HostNetwork {
    $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
        Sort-Object { $_.RouteMetric + (Get-NetIPInterface -InterfaceIndex $_.InterfaceIndex -AddressFamily IPv4).InterfaceMetric } |
        Where-Object { (Get-NetAdapter -InterfaceIndex $_.InterfaceIndex -ErrorAction SilentlyContinue).Virtual -eq $false } |
        Select-Object -First 1
    if (-not $route) { throw "No network connection with a default gateway found" }
    $adapter = Get-NetAdapter -InterfaceIndex $route.InterfaceIndex
    $addr = Get-NetIPAddress -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4 | Select-Object -First 1
    [pscustomobject]@{
        Adapter = $adapter.InterfaceDescription
        Index   = $route.InterfaceIndex
        Ip      = $addr.IPAddress
        Prefix  = [int]$addr.PrefixLength
        Gateway = $route.NextHop
    }
}

# IPv6 link-local address of a VM, calculated from its MAC (EUI-64), e.g.
# 08:00:27:51:00:01 -> fe80::a00:27ff:fe51:1%6   (%6 = laptop network card index)
# Linux sets this address on every network card by itself, without DHCP and in any
# network, so the laptop can always reach the VM through the bridged adapter.
function Get-LinkLocal([string]$Mac, [int]$Index) {
    $b = $Mac -split '[:-]' | ForEach-Object { [Convert]::ToInt32($_, 16) }
    $b[0] = $b[0] -bxor 2                                  # flip the "universal/local" bit
    $w = @(($b[0] * 256 + $b[1]), ($b[2] * 256 + 0xff), (0xfe * 256 + $b[3]), ($b[4] * 256 + $b[5]))
    "fe80::" + (($w | ForEach-Object { '{0:x}' -f $_ }) -join ':') + "%$Index"
}

# SSH to a VM from the laptop: through the NAT card port forwarding
# 127.0.0.1:<SshPort> -> VM:22. Does not depend on Wi-Fi at all.
function Get-SshArgs([string]$Key, [int]$Port) {
    (Get-SshOptions $Key) + @('-p', "$Port")
}

# Current IPv4 of the bridged card of a VM (DHCP of the network the laptop is in, or "").
function Find-VmIp([string]$Mac, [string]$User, [string]$Key, [int]$Port) {
    # IPv4 of the bridged card only (the one with this MAC), not of the NAT card
    $mac = $Mac.ToLower() -replace '-', ':'
    # (no double quotes inside: Windows PowerShell 5.1 breaks them when calling ssh.exe)
    $cmd = 'for i in /sys/class/net/*; do [ $(cat $i/address) = MAC ] && ip -4 -o addr show dev ${i##*/} scope global; done | awk ''{print $4}'' | cut -d/ -f1 | head -1' -replace 'MAC', $mac
    $ip = & ssh @(Get-SshArgs $Key $Port) "$User@127.0.0.1" $cmd 2>$null
    if ($LASTEXITCODE -eq 0 -and "$ip".Trim()) { return "$ip".Trim() }
    return ""
}

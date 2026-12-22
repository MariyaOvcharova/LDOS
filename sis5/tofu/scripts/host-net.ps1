# OpenTofu "external" data source: tells which network the laptop uses right now.
# Output (JSON): adapter (name for the VirtualBox bridged adapter), ip, prefix, gateway
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"

$net = Get-HostNetwork
@{
    adapter = $net.Adapter
    ip      = $net.Ip
    prefix  = "$($net.Prefix)"
    gateway = "$($net.Gateway)"
} | ConvertTo-Json -Compress

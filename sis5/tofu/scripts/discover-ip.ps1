# OpenTofu "external" data source: addresses of a VM.
# Input (JSON on stdin): {"mac": "08:00:27:51:00:01", "user": "mariya", "key": "path", "port": "2251"}
# Output (JSON): ip         = IPv4 of the bridged card ("" if the network gives no DHCP or VM is off)
#                ll         = IPv6 link-local of the bridged card (from the MAC), used by Ansible
#                link_local = the same with the laptop card index, e.g. fe80::...%6
# 'Continue': with 'Stop' Windows PowerShell 5.1 treats any ssh.exe stderr text as an error
$ErrorActionPreference = 'Continue'
. "$PSScriptRoot\common.ps1"

$q = [Console]::In.ReadToEnd() | ConvertFrom-Json
$ip = ""
if (Test-Path $q.key) {
    Protect-Key $q.key
    $ip = Find-VmIp $q.mac $q.user $q.key ([int]$q.port)
}
$index = try { (Get-HostNetwork).Index } catch { 0 }
$ll = Get-LinkLocal $q.mac $index
@{ ip = "$ip"; link_local = $ll; ll = ($ll -replace '%.*$', '') } | ConvertTo-Json -Compress

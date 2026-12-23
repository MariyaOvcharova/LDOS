# Waits until the VM is installed (or cloned), booted and I can log in with my SSH key.
# Connects through the NAT port forwarding 127.0.0.1:<Port> -> VM:22 (works in any network).
param([int]$Port, [string]$User, [string]$Key, [int]$TimeoutMinutes = 60)
. "$PSScriptRoot\common.ps1"

Protect-Key $Key
$opts = Get-SshArgs $Key $Port
$deadline = (Get-Date).AddMinutes($TimeoutMinutes)

Write-Host "Waiting for the VM on 127.0.0.1:$Port ..."
while ((Get-Date) -lt $deadline) {
    # Login only works on the installed system: the installer has no copy of my key.
    # Ready = sudo rule exists, cloud-init finished, NAT card has IPv4 (internet).
    $out = & ssh @opts "$User@127.0.0.1" "sudo -n test -f /etc/sudoers.d/90-$User && { cloud-init status --wait >/dev/null; ip -4 -o addr show scope global | grep -q inet && hostname && echo READY; }" 2>$null
    if ($LASTEXITCODE -eq 0 -and "$out" -match 'READY') {
        Write-Host "VM $(("$out" -split '\s+')[0]) is ready (127.0.0.1:$Port)."
        exit 0
    }
    Write-Host "  $(Get-Date -Format HH:mm:ss) not ready yet, waiting 30 s"
    Start-Sleep -Seconds 30
}
throw "Timeout: VM on port $Port did not become ready in $TimeoutMinutes minutes"

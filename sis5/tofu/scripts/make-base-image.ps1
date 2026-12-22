# Makes the base image from a freshly installed VM (before Ansible):
# 1) "generalize" the VM: remove everything unique (machine-id, SSH host keys,
#    cloud-init state, installer network config), so clones get their own identity
# 2) power it off and copy its disk to the base image file
param(
    [string]$VBoxManage = 'C:/Program Files/Oracle/VirtualBox/VBoxManage.exe',
    [string]$Name, [int]$SshPort, [string]$User = 'mariya', [string]$Key = "$PSScriptRoot\..\.generated\sis5_ed25519",
    [string]$BaseImage
)
$ErrorActionPreference = 'Continue'
. "$PSScriptRoot\common.ps1"

if (Test-Path $BaseImage) { throw "Base image already exists: $BaseImage" }
Protect-Key $Key
Write-Host "Generalizing $Name (127.0.0.1:$SshPort)"

$prep = @'
set -e
sudo apt-get clean
# cloud-init: the Ubuntu installer disabled it after the first boot (and its networking);
# turn it on again so clones read the NoCloud "cidata" disk; forget this instance
sudo rm -f /etc/cloud/cloud.cfg.d/99-installer.cfg /etc/cloud/cloud.cfg.d/90-installer-network.cfg
sudo rm -f /etc/cloud/cloud.cfg.d/00-subiquity-disable-cloudinit-networking.cfg
echo 'datasource_list: [ NoCloud, None ]' | sudo tee /etc/cloud/cloud.cfg.d/95-sis5-datasource.cfg >/dev/null
sudo rm -f /etc/cloud/cloud-init.disabled
sudo rm -f /etc/netplan/*.yaml
# unique data: SSH host keys, machine-id (DHCP uses it)
sudo rm -f /etc/ssh/ssh_host_*
sudo cloud-init clean --logs --seed --machine-id
sudo truncate -s 0 /etc/machine-id
rm -f ~/.bash_history
# last step: remove the sudo rule (cidata adds it again) and power off in one command
sudo sh -c 'rm -f /etc/sudoers.d/90-USER; shutdown -h +0' || true
'@ -replace 'USER', $User

& ssh @(Get-SshArgs $Key $SshPort) "$User@127.0.0.1" ($prep -replace "`r", '')
if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 255) { throw "Generalizing failed (exit $LASTEXITCODE)" }
Write-Host "Waiting for $Name to power off"
$off = $false
for ($i = 0; $i -lt 60; $i++) {
    if ((& $VBoxManage showvminfo $Name --machinereadable) -match '^VMState="poweroff"') { $off = $true; break }
    Start-Sleep -Seconds 3
}
if (-not $off) { throw "$Name did not power off" }

$src = ((& $VBoxManage showvminfo $Name --machinereadable) | Select-String '^"SATA-0-0"="(.*)"').Matches.Groups[1].Value
New-Item -ItemType Directory -Force (Split-Path $BaseImage) | Out-Null
Write-Host "> VBoxManage clonemedium disk $src $BaseImage"
& $VBoxManage clonemedium disk $src $BaseImage --format VDI
if ($LASTEXITCODE -ne 0) { throw "clonemedium failed" }
# keep the base image as a plain file, not registered in VirtualBox
& $VBoxManage closemedium disk $BaseImage
Write-Host "Base image ready: $BaseImage"

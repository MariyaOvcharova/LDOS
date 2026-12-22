# Copies the playbook, inventory and SSH key to the frontend (Ansible control node)
# and runs the playbook there for all VMs.
# The frontend is reached through the NAT port forwarding 127.0.0.1:<Port> -> VM:22.
param([int]$Port, [string]$User, [string]$Key, [string]$AnsibleDir, [string]$Inventory)
$ErrorActionPreference = 'Continue'   # see create-vm.ps1; errors are checked by exit code
. "$PSScriptRoot\common.ps1"

Protect-Key $Key
$opts = Get-SshArgs $Key $Port
$scpOpts = (Get-SshOptions $Key) + @('-P', "$Port")   # scp uses -P for the port
$target = "$User@127.0.0.1"
$scpTarget = "$User@127.0.0.1"

function Remote([string]$Cmd) {
    Write-Host "> ssh $target '$Cmd'"
    # exit code 255 = ssh could not connect (short Wi-Fi drop): try again up to 5 times
    for ($try = 1; $try -le 5; $try++) {
        & ssh @opts $target $Cmd
        if ($LASTEXITCODE -ne 255) { break }
        Write-Host "  connection failed, retry $try/5 in 10 s"
        Start-Sleep -Seconds 10
    }
    if ($LASTEXITCODE -ne 0) { throw "Remote command failed: $Cmd" }
}

Remote "mkdir -p ~/sis5-ansible ~/.ssh"

Write-Host "> scp playbooks, inventory and key to the frontend"
$files = @(Get-ChildItem "$AnsibleDir\*.yml" | ForEach-Object FullName) + $Inventory
& scp @scpOpts $files "${scpTarget}:sis5-ansible/"
if ($LASTEXITCODE -ne 0) { throw "scp failed" }
& scp @scpOpts $Key "${scpTarget}:.ssh/sis5_ed25519"
if ($LASTEXITCODE -ne 0) { throw "scp of the key failed" }
Remote "chmod 600 ~/.ssh/sis5_ed25519"

# Install Ansible on the control node (apt waits if unattended-upgrades holds the lock)
# (dpkg --configure -a finishes a package install that was interrupted before)
Remote "sudo DEBIAN_FRONTEND=noninteractive dpkg --configure -a && sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 update -q && sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 install -y -q ansible && ansible --version | head -1"

# Run the full playbook: SIS1-4 setup + SIS5 Docker, with smoke tests
Remote "cd ~/sis5-ansible && ANSIBLE_FORCE_COLOR=0 ansible-playbook -i inventory.ini site.yml"

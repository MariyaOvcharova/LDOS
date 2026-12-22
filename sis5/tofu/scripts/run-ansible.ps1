# Copies the Ansible folder (playbooks, roles, group_vars), inventory and SSH key to
# the frontend (Ansible control node) and runs a playbook there for all VMs.
# The frontend is reached through the NAT port forwarding 127.0.0.1:<Port> -> VM:22.
#   -Playbook  which playbook to run (default site.yml, e.g. restore.yml)
#   -Tags      run only these tags (e.g. "smoke" or "backend,smoke")
param([int]$Port, [string]$User, [string]$Key, [string]$AnsibleDir, [string]$Inventory,
      [string]$Playbook = 'site.yml', [string]$Tags = '')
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

# Fresh copy every time, so files deleted on the laptop do not stay on the VM
Remote "rm -rf ~/sis5-ansible && mkdir -p ~/sis5-ansible ~/.ssh"

Write-Host "> scp playbooks, roles, group_vars, inventory and key to the frontend"
$files = @(Get-ChildItem $AnsibleDir | ForEach-Object FullName) + $Inventory
& scp -r @scpOpts $files "${scpTarget}:sis5-ansible/"
if ($LASTEXITCODE -ne 0) { throw "scp failed" }
& scp @scpOpts $Key "${scpTarget}:.ssh/sis5_ed25519"
if ($LASTEXITCODE -ne 0) { throw "scp of the key failed" }
Remote "chmod 600 ~/.ssh/sis5_ed25519"

# Wait for the apt / dpkg lock. After boot cloud-init and unattended-upgrades use apt,
# and "dpkg --configure -a" does NOT wait for the lock: it failed with
# "Could not get lock /var/lib/dpkg/lock-frontend". So: wait for cloud-init, then
# wait (max 20 min) until no process holds one of the lock files.
$waitLock = @'
sudo cloud-init status --wait >/dev/null 2>&1 || true
for i in $(seq 1 240); do
  if ! sudo fuser /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/lib/apt/lists/lock /var/cache/apt/archives/lock >/dev/null 2>&1; then
    echo apt lock is free; exit 0
  fi
  echo apt is busy - another install is running, waiting 5 s, try $i of 240; sleep 5
done
echo apt lock still busy after 20 min; exit 1
'@ -replace "`r", ''   # no double quotes inside: PowerShell 5.1 breaks them in ssh arguments
Remote $waitLock

# Install Ansible on the control node. Lock::Timeout = wait for the lock also inside apt,
# Acquire::Retries = repeat a failed download (bad Wi-Fi).
# (dpkg --configure -a finishes a package install that was interrupted before)
$apt = 'sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=5'
Remote "sudo DEBIAN_FRONTEND=noninteractive dpkg --configure -a && $apt update -q && $apt install -y -q ansible && ansible --version | head -1"

# Run the playbook (default: full site.yml = all roles + smoke tests)
$tagArg = if ($Tags) { " --tags '$Tags'" } else { '' }
Remote "cd ~/sis5-ansible && ANSIBLE_FORCE_COLOR=0 ansible-playbook -i inventory.ini $Playbook$tagArg"

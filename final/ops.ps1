# SIS6 "one button": every action of the project with one command.
# Used by the GitHub Actions workflow (.github/workflows/deploy.yml) and by hand:
#   .\ops.ps1 plan | apply | destroy | smoke | restore | site
#
# plan / apply / destroy  OpenTofu (VMs + full Ansible run inside apply)
# smoke                   only the smoke tests      (site.yml --tags smoke)
# restore                 restore from the backup   (restore.yml, then smoke tests)
# site                    Ansible again, no VM change (site.yml)
#
# VM password: if $env:VM_PASSWORD is set (GitHub Secret in the workflow), it is given
# to OpenTofu with -var and wins over terraform.tfvars. It is never written to a file in git.
param(
    [Parameter(Mandatory)][ValidateSet('plan', 'apply', 'destroy', 'smoke', 'restore', 'site')]
    [string]$Action,
    [string]$Tags = ''
)
$ErrorActionPreference = 'Stop'
$tofuDir = Join-Path $PSScriptRoot 'tofu'
$gen = Join-Path $tofuDir '.generated'

function Invoke-Tofu([string[]]$TofuArgs) {
    if ($env:VM_PASSWORD -and $TofuArgs[0] -ne 'init') { $TofuArgs += "-var=vm_password=$($env:VM_PASSWORD)" }
    Write-Host "> tofu $($TofuArgs | Where-Object { $_ -notlike '-var=vm_password=*' })"
    & tofu "-chdir=$tofuDir" @TofuArgs
    if ($LASTEXITCODE -ne 0) { throw "tofu $($TofuArgs[0]) failed (exit $LASTEXITCODE)" }
}

function Invoke-Ansible([string]$Playbook, [string]$Tags) {
    if (-not (Test-Path "$gen\inventory.ini")) { throw "No VMs yet: run '.\ops.ps1 apply' first" }
    # Frontend = Ansible control node; its SSH port comes from the tofu state
    $vms = (& tofu "-chdir=$tofuDir" output -json vms | ConvertFrom-Json)
    $front = $vms.PSObject.Properties | Where-Object { $_.Value.role -eq 'frontend' } | Select-Object -First 1
    if ($front.Value.ssh -notmatch '-p (\d+) (\S+)@') { throw "Cannot read the frontend SSH port from 'tofu output vms'" }
    & "$tofuDir\scripts\run-ansible.ps1" -Port ([int]$Matches[1]) -User $Matches[2] `
        -Key "$gen\sis5_ed25519" -AnsibleDir (Join-Path $PSScriptRoot 'ansible') `
        -Inventory "$gen\inventory.ini" -Playbook $Playbook -Tags $Tags
}

switch ($Action) {
    'plan'    { Invoke-Tofu @('init', '-input=false'); Invoke-Tofu @('plan', '-input=false') }
    'apply'   { Invoke-Tofu @('init', '-input=false'); Invoke-Tofu @('apply', '-input=false', '-auto-approve') }
    'destroy' { Invoke-Tofu @('init', '-input=false'); Invoke-Tofu @('destroy', '-input=false', '-auto-approve') }
    'smoke'   { Invoke-Ansible 'site.yml' 'smoke' }
    'restore' { Invoke-Ansible 'restore.yml' '' }
    'site'    { Invoke-Ansible 'site.yml' $Tags }
}
Write-Host "ops.ps1 $Action finished OK"

# Connects the VM network card (NIC 1, bridged) to the laptop's current network card.
# Runs when the laptop changes from Wi-Fi to cable (or back). Works on a running VM.
param([string]$VBoxManage, [string]$Name, [string]$Bridge)

$info = & $VBoxManage showvminfo $Name --machinereadable
$current = ($info | Select-String '^bridgeadapter1="(.*)"').Matches.Groups[1].Value
if ($current -eq $Bridge) { Write-Host "$Name is already bridged to '$Bridge'"; exit 0 }

if ($info -match '^VMState="running"') {
    & $VBoxManage controlvm $Name nic1 bridged $Bridge
} else {
    & $VBoxManage modifyvm $Name --nic1 bridged --bridgeadapter1 $Bridge
}
if ($LASTEXITCODE -ne 0) { throw "Could not change bridged adapter of $Name" }
Write-Host "$Name is now bridged to '$Bridge' (was '$current')"

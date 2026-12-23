# Powers off one VM and deletes it with all its files.
param([string]$VBoxManage, [string]$Name, [string]$Folder)

$existing = & $VBoxManage list vms
if (-not ($existing -match "^`"$([regex]::Escape($Name))`" ")) {
    Write-Host "VM '$Name' does not exist, nothing to delete."
} else {
    Write-Host "> VBoxManage controlvm $Name poweroff"
    & $VBoxManage controlvm $Name poweroff 2>$null
    Start-Sleep -Seconds 5
    Write-Host "> VBoxManage unregistervm $Name --delete"
    & $VBoxManage unregistervm $Name --delete
    if ($LASTEXITCODE -ne 0) { throw "Could not delete VM '$Name'" }
}

$vmDir = Join-Path $Folder $Name
if (Test-Path $vmDir) { Remove-Item -Recurse -Force $vmDir }
Write-Host "VM '$Name' deleted."

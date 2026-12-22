# Creates one VirtualBox VM and starts the unattended Ubuntu install.
param(
    [string]$VBoxManage, [string]$Name, [string]$Folder, [string]$Iso,
    [int]$Cpus, [int]$Memory, [int]$Disk, [string]$IntNet, [string]$Mac,
    [string]$MacNat, [int]$AppPort, [int]$SshPort,
    [string]$User, [string]$PasswordFile, [string]$UserData,
    # image mode: clone this base disk instead of installing from the ISO
    [string]$BaseImage = '', [string]$CidataDir = ''
)
# 'Continue': in Windows PowerShell 5.1 'Stop' turns any stderr text of VBoxManage
# (even progress "0%...10%") into an error. We check $LASTEXITCODE instead.
$ErrorActionPreference = 'Continue'

function VBox {
    Write-Host "> VBoxManage $($args -join ' ')"
    & $VBoxManage @args
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage failed: $($args -join ' ')" }
}

if (-not $BaseImage -and -not (Test-Path $Iso)) { throw "ISO not found: $Iso" }
if (-not (Test-Path $PasswordFile)) { throw "Password file not found: $PasswordFile" }

# Do not overwrite a VM that already exists (for example, created by hand)
$existing = & $VBoxManage list vms
if ($existing -match "^`"$([regex]::Escape($Name))`" ") {
    throw "VM '$Name' already exists. Delete it or run 'tofu destroy' first."
}

$vmDir = Join-Path $Folder $Name
# PowerShell variables are case-insensitive: $diskFile must not be called $disk ($Disk = size)
$diskFile = Join-Path $vmDir "$Name.vdi"
New-Item -ItemType Directory -Force $Folder | Out-Null

try {
    # 1. Register an empty VM
    VBox createvm --name $Name --ostype Ubuntu25_64 --basefolder $Folder --register

    # 2. Resources, firmware, video, network:
    #    NIC 1 internal network = private subnet only between my VMs (fixed IPs, no Wi-Fi needed)
    #    NIC 2 NAT = internet for the VM in any network + port forwarding from the laptop
    VBox modifyvm $Name --cpus $Cpus --memory $Memory --vram 16 --graphicscontroller vmsvga `
        --firmware bios --ioapic on --rtcuseutc on `
        --nic1 intnet --intnet1 $IntNet --macaddress1 $Mac --cableconnected1 on `
        --nic2 nat --macaddress2 $MacNat --cableconnected2 on `
        --boot1 disk --boot2 dvd --boot3 none --boot4 none --audio-enabled off
    # port forwarding through NAT (only on the laptop itself, 127.0.0.1):
    #   localhost:SshPort -> VM:22   (OpenTofu scripts log in here, works in any network)
    #   localhost:AppPort -> VM:80   (web site through nginx on the frontend)
    VBox modifyvm $Name --natpf2 "ssh,tcp,127.0.0.1,$SshPort,,22"
    VBox modifyvm $Name --natpf2 "web,tcp,127.0.0.1,$AppPort,,80"

    VBox storagectl $Name --name SATA --add sata --controller IntelAhci --portcount 2
    VBox storagectl $Name --name IDE --add ide --controller PIIX4

    if ($BaseImage) {
        # ---- image mode: copy of the prepared Ubuntu disk + cloud-init "cidata" disk ----
        if (-not (Test-Path $BaseImage)) { throw "Base image not found: $BaseImage" }
        # 3. Disk: linked clone = differencing disk on top of the base image.
        #    The VM writes only its own changes; the base image is shared and never changed.
        #    Seconds instead of copying ~4 GB, and much less space on D:.
        #    (showmediuminfo registers the base image in VirtualBox if it is not yet)
        $info = & $VBoxManage showmediuminfo disk $BaseImage
        if ($LASTEXITCODE -ne 0) { throw "Cannot open base image $BaseImage" }
        VBox createmedium disk --filename $diskFile --diffparent $BaseImage --format VDI
        $capacity = [int](($info | Select-String '^Capacity:\s+(\d+)').Matches.Groups[1].Value)
        if ($capacity -lt $Disk) {
            # grow the virtual disk if the VM wants more than the base image has
            & $VBoxManage modifymedium disk $diskFile --resize $Disk 2>$null | Out-Null
        }
        VBox storageattach $Name --storagectl SATA --port 0 --device 0 --type hdd --medium $diskFile

        # 4. Virtual CD with label CIDATA: user-data, meta-data, network-config for cloud-init.
        #    A .viso file is a text description of an ISO; VirtualBox builds the ISO on the fly.
        $viso = Join-Path $vmDir "cidata.viso"
        $lines = @(
            "--iprt-iso-maker-file-marker-bourne-sh $([guid]::NewGuid())",
            "--volume-id=CIDATA",
            "--joliet", "--rock-ridge"
        ) + (Get-ChildItem $CidataDir -File | ForEach-Object { "'/$($_.Name)=$($_.FullName -replace '\\','/')'" })
        [IO.File]::WriteAllLines($viso, $lines)
        VBox storageattach $Name --storagectl IDE --port 0 --device 0 --type dvddrive --medium $viso

        # 5. Start the VM in background; cloud-init sets hostname, SSH key, network on first boot
        VBox startvm $Name --type headless
        Write-Host "VM '$Name' created from base image, first boot is running (1-3 minutes)."
        exit 0
    }

    # ---- iso mode: new empty disk + unattended install from the Ubuntu ISO ----
    # 3. Disk: new dynamic VDI disk on the SATA controller
    VBox createmedium disk --filename $diskFile --size $Disk --format VDI
    VBox storageattach $Name --storagectl SATA --port 0 --device 0 --type hdd --medium $diskFile

    # 4-5. Unattended install with my autoinstall template (VirtualBox attaches the ISO
    #      to the IDE controller), VM starts in background
    VBox unattended install $Name --iso=$Iso --user=$User --password-file=$PasswordFile `
        --full-user-name=$User --hostname="$Name.local" --locale=en_US --time-zone=UTC `
        --script-template=$UserData --start-vm=headless
}
catch {
    # OpenTofu does not run the destroy script for a failed ("tainted") resource,
    # so a half-created VM is removed here.
    Write-Host "ERROR: $_"
    Write-Host "Removing the half-created VM '$Name'"
    & $VBoxManage controlvm $Name poweroff 2>$null | Out-Null
    & $VBoxManage unregistervm $Name --delete 2>$null | Out-Null
    exit 1
}

Write-Host "VM '$Name' created, Ubuntu install is running (takes 10-30 minutes)."

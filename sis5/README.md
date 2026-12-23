# SIS 5 — VM provisioning with OpenTofu

> **Archive copy: SIS 5 as it was submitted** (same as git tag `sis5`).
> The project was developed further in [`../final`](../final) — use that folder to run it.
> Do not run both: they create VMs with the same names.

Author: Mariya Ovcharova

One command (`tofu apply`) creates both project VMs in VirtualBox, installs Ubuntu
(from the ISO or from a prepared base image) and then runs the Ansible playbook from
SIS 4 plus Docker with my own image from Docker Hub. `tofu destroy` deletes them.

```
tofu apply
  ├─ data external host_net   host-net.ps1    → which laptop network card has internet now
  ├─ tls_private_key          SSH key pair for the VMs
  ├─ local_file user_data     iso mode:   Ubuntu autoinstall config
  ├─ local_file cidata_*      image mode: cloud-init user-data / meta-data / network-config
  ├─ terraform_data vm        create-vm.ps1   → VBoxManage createvm / modifyvm / storagectl
  │                                             iso:   createmedium + unattended install
  │                                             image: clonemedium base disk + cidata .viso
  │                           destroy-vm.ps1  → (on destroy) controlvm poweroff + unregistervm --delete
  ├─ terraform_data bridge    set-bridge.ps1  → re-bridge NIC 1 if the laptop changed card
  ├─ terraform_data wait_ssh  wait-ssh.ps1    → waits until SSH with the key + sudo work
  ├─ data external vm_ip      discover-ip.ps1 → addresses of every VM (every plan/apply)
  ├─ local_file inventory     Ansible inventory
  └─ terraform_data ansible   run-ansible.ps1 → copies ansible/ to the frontend (control node),
                                                installs Ansible there and runs site.yml
```

## Folders

| Folder | What is inside |
|---|---|
| `app/` | Flask web app + `Dockerfile`. Image: `mariyaovcharova/sis5-app:1.0` on Docker Hub |
| `ansible/` | `site.yml` (SIS 1–4 playbook, smoke tests 1–14) + `docker.yml` (Docker, my container, smoke tests 15–16) |
| `tofu/` | OpenTofu config, templates and PowerShell scripts for VBoxManage |

## VMs (defined in `tofu/terraform.tfvars`)

| VM | Role | CPU | RAM | Disk | NIC 1 | NIC 2 | App |
|---|---|---|---|---|---|---|---|
| sis5-frontend | Nginx, Ansible control node, container | 1 | 1536 MB | 25 GB VDI, SATA AHCI | bridged, MAC 08:00:27:51:00:01 | NAT | localhost:5051 |
| sis5-backend | excuse-api, container | 1 | 1536 MB | 25 GB VDI, SATA AHCI | bridged, MAC 08:00:27:52:00:02 | NAT | localhost:5052 |

OS image: `ubuntu-26.04.1-live-server-amd64.iso` (VirtualBox type `Ubuntu25_64`, BIOS,
VMSVGA 16 MB, IDE PIIX4 for the CD).

## Network: works in any Wi-Fi

The laptop moves between networks (home Wi-Fi 192.168.0.x, phone hotspot 172.20.10.x,
university 10.212.x.x with no DHCP for VMs), so nothing is hard-coded:

* **NIC 1 bridged** — the VM is a device in the same network as the laptop. The host card
  is found automatically (`host-net.ps1`). IPv4 comes from DHCP if the network gives one.
* **IPv6 link-local** — Linux makes `fe80::…` from the MAC by itself, in any network and
  without DHCP. OpenTofu (SSH from Windows) and Ansible (frontend → backend) use it, so
  they always work.
* **NIC 2 NAT** — internet for apt and `docker pull` in any network. Port forwarding
  `127.0.0.1:5051/5052 → VM:5000` opens my app in the laptop browser.

## Two install modes (`install_mode` in terraform.tfvars)

* `iso` — VBoxManage unattended install from the Ubuntu ISO with my autoinstall template
  (`templates/user-data.tftpl`). 20–60 min, depends on internet speed.
* `image` — clone the base image `D:/sis5-vms/base/ubuntu-26.04-base.vdi` and configure the
  clone with cloud-init (a virtual CD with label `CIDATA`). About 3 minutes.
  The base image is made once from a fresh iso-mode VM with `scripts/make-base-image.ps1`
  (removes machine-id, SSH host keys, cloud-init state, so every clone is a new machine).

## Docker image

```powershell
cd app
docker build -t mariyaovcharova/sis5-app:1.0 .
docker run -d -p 5000:5000 mariyaovcharova/sis5-app:1.0
curl http://localhost:5000/health
docker push mariyaovcharova/sis5-app:1.0
```

## Run (Windows host)

Requirements: VirtualBox 7.2, OpenTofu, Windows OpenSSH client.

```powershell
cd tofu
copy terraform.tfvars.example terraform.tfvars   # set ISO path, password, install_mode
tofu init
tofu plan
tofu apply        # create VMs + Ansible
tofu output       # addresses, ssh commands, app URLs
tofu destroy      # deletes only sis5-frontend and sis5-backend
```

`terraform.tfvars`, state files and `.generated/` (private key, password, cidata) are in `.gitignore`.

# Final Project — IT Excuse Generator infrastructure

Author: Mariya Ovcharova · LDOS · individual project (1 student: 2 VMs, several services,
data storage with backup and recovery, local setup).

A small web application — the **IT Excuse Generator** — deployed on two Ubuntu VMs in
VirtualBox **from one command**. OpenTofu creates the VMs, Ansible configures everything,
smoke tests prove that it works. The focus is infrastructure: automation, Linux security,
systemd + containers with self-healing, backups and recovery.

```powershell
cd sis5
.\ops.ps1 apply      # = tofu apply: VMs + Ansible + 31 smoke tests, nothing manual
# open http://localhost:5051/
```

## Architecture

```mermaid
flowchart LR
  subgraph host["Windows laptop (host)"]
    tofu["OpenTofu<br/>tofu apply"]
    gh["GitHub Actions<br/>self-hosted runner"]
    browser["Browser<br/>localhost:5051"]
  end

  subgraph vbox["VirtualBox"]
    subgraph fe["sis5-frontend · 10.10.10.11"]
      nginx["nginx :80<br/>web page + reverse proxy<br/>+ load balancer"]
      ctr1["Docker sis5-app<br/>127.0.0.1:5000"]
      ansible["Ansible<br/>control node"]
    end
    subgraph be["sis5-backend · 10.10.10.12"]
      api["excuse-api.service<br/>Python API :8000<br/>systemd sandbox"]
      redis[("Redis :6379<br/>localhost only<br/>password")]
      ctr2["Docker sis5-app<br/>10.10.10.12:5000"]
      backup["excuse-backup.timer<br/>daily, keep 7"]
      arch[("/var/backups/excuse-db")]
    end
  end

  gh --> tofu
  tofu -- "VBoxManage<br/>linked clones" --> vbox
  tofu -- "SSH 127.0.0.1:2251" --> ansible
  ansible -- "SSH 10.10.10.12" --> be
  browser -- "NAT 5051 → 80" --> nginx
  nginx -- "/api/ (internal net)" --> api
  nginx -- "/info/ round robin" --> ctr1
  nginx -- "/info/ round robin" --> ctr2
  api --> redis
  backup -- "redis-cli --rdb + tar" --> arch
```

Request path: **browser → nginx (frontend) → Excuse API (backend, systemd) → Redis**.
`/info/` is load balanced by nginx over my Docker container on **both** VMs: if one
container is down, nginx sends the request to the other one.

### Network

Every VM has two network cards:

| Card | Type | Address | Used for |
|---|---|---|---|
| NIC 1 `enp0s3` | VirtualBox **internal network** `sis-net` | 10.10.10.0/24, fixed IP | traffic between the VMs only (nginx → API, Ansible → backend). Not reachable from the laptop or the Wi-Fi |
| NIC 2 `enp0s8` | NAT | 10.0.3.15 (DHCP) | internet (apt, Docker Hub) + port forwarding from the laptop, only on 127.0.0.1 |

Port forwarding (laptop → VM): `127.0.0.1:2251 → frontend:22`, `127.0.0.1:2252 → backend:22`,
`127.0.0.1:5051 → frontend:80`. The project works in any Wi-Fi (home, phone, university
without DHCP for VMs), because nothing depends on the laptop's network.

### Ports and firewall (UFW: default deny incoming)

| VM | Port | Open for | Service |
|---|---|---|---|
| frontend | 22/tcp | anyone who reaches the VM (only NAT forward on the laptop) | SSH, key only, fail2ban |
| frontend | 80/tcp | anyone | nginx |
| frontend | 5000 | **127.0.0.1 only** (Docker publishes on loopback) | container |
| backend | 22/tcp | NAT forward + frontend | SSH, key only, fail2ban |
| backend | 8000/tcp | **only 10.10.10.0/24** (UFW rule) | excuse-api |
| backend | 5000 | **only 10.10.10.12** (internal IP) | container |
| backend | 6379 | **only 127.0.0.1 / ::1** (Redis `bind`) | Redis |

Docker port publishing goes around UFW, so containers are never published on `0.0.0.0` —
only on a private address.

## Security

**Users and permissions** (role table from SIS 2, extended):

| User / group | Type | Can do |
|---|---|---|
| `mariya` | admin, sudo | Ansible, SSH with key |
| `deploy-bot` (group `develop-team`) | deploy / backups | SSH with key; sudo **only** `systemctl restart excuse-api.service`; owns `/var/backups/excuse-db` (700) |
| `excuse-api` | system user, `nologin`, no home | runs the API only; reads the code, writes only `/var/log/excuse-gen` |
| `redis` | system user, `nologin` | only owner of `/var/lib/redis` (700) |
| `appuser` | inside the container | non-root user of the Flask app |

**Hardening:**

* SSH: no passwords, no root login, `AllowUsers mariya deploy-bot`, `MaxAuthTries 3`
  (`/etc/ssh/sshd_config.d/10-hardening.conf`); fail2ban bans an IP for 1 h after 5 failures.
* Firewall UFW: default deny incoming, only the ports in the table above.
* Kernel (`/etc/sysctl.d/60-hardening.conf`): rp_filter, no ICMP redirects / source routing,
  SYN cookies, `dmesg_restrict`, `kptr_restrict`.
* Secrets: the Redis password is generated **on the backend** (`openssl rand`), file
  `/etc/excuse-api/redis.pass` is root-only (600). The API and the backup get it from systemd
  `LoadCredential=` — a private copy only for that process. Not in git, not in the OpenTofu
  state. The VM password is a GitHub Secret (`VM_PASSWORD`) / local `terraform.tfvars` (gitignored).
* Redis: `bind 127.0.0.1 -::1`, `requirepass`, `CONFIG`/`DEBUG`/`MODULE` disabled, memory limit.
* nginx: `server_tokens off`, security headers (CSP, X-Frame-Options, nosniff), request rate
  limit for `/api/` (10 r/s), body size limit 4 KB. The web page never uses `innerHTML` (no XSS).

**Process isolation:**

* `excuse-api.service`: own user, `NoNewPrivileges`, `ProtectSystem=strict`, `ProtectHome`,
  `PrivateTmp`, `PrivateDevices`, no capabilities, `SystemCallFilter=@system-service`,
  `RestrictAddressFamilies`, `MemoryMax=128M`, `TasksMax=64` —
  `systemd-analyze security` exposure **below 5** (checked by smoke test 27).
* Container: Dockerfile with `python:3.12-slim`, non-root `appuser`, healthcheck;
  started with `--read-only`, `--cap-drop ALL`, `no-new-privileges`, `--memory 128m`,
  `--pids-limit 100`.
* Backup job: systemd sandbox, may only write `/var/backups/excuse-db`.

## Self-healing

| What breaks | Who repairs it |
|---|---|
| API process crashes | systemd `Restart=always`, `RestartSec=5` (smoke test 21 kills it with `kill -9`) |
| container process crashes | Docker `--restart unless-stopped` (smoke test 20) |
| container is unhealthy | Docker healthcheck every 15 s → `unhealthy` status |
| one container is down | nginx `max_fails` → uses the container on the other VM |
| VM reboot | all services `enabled` |
| files or data lost | `restore.yml` from the daily backup (see below) |
| apt is locked by unattended-upgrades | `run-ansible.ps1` waits for the dpkg lock; apt / `docker pull` retry |

Note: `docker kill` is a **manual** stop for Docker, so `unless-stopped` correctly does
not restart it. A real crash is simulated by killing the container's main process.

## Backup and recovery

* `roles/backup`: `/usr/local/bin/excuse-backup.sh` runs **as deploy-bot** by
  `excuse-backup.timer` every day at 03:00 (`Persistent=true`).
* Archive `/var/backups/excuse-db/excuse-backup-YYYY-MM-DD_HHMMSS.tar.gz` contains the API
  code, the logs and a **Redis snapshot** (`redis-cli --rdb`). Only the last 7 are kept.
* `ansible/restore.yml` takes the newest archive (or `-e restore_archive=...`), restores the
  files and the Redis database, restarts the services and runs all smoke tests.

Demo:

```powershell
ssh -i tofu\.generated\sis5_ed25519 -p 2252 mariya@127.0.0.1
  sudo rm /opt/excuse-api/app/main.py         # break the code
  REDISCLI_AUTH=$(sudo cat /etc/excuse-api/redis.pass) redis-cli FLUSHALL   # lose the data
.\ops.ps1 restore                              # restore.yml -> everything is back, tests green
```

## Automation

```
.\ops.ps1 plan | apply | destroy | smoke | restore | site
```

`tofu apply` does everything in order:

```
tls_private_key            SSH key pair for the VMs
local_file user_data       iso mode:   Ubuntu autoinstall config (static IP in sis-net)
local_file cidata_*        image mode: cloud-init user-data / meta-data / network-config
terraform_data vm          create-vm.ps1   VBoxManage: VM, internal network + NAT, linked clone
                           destroy-vm.ps1  (on destroy) poweroff + unregistervm --delete
terraform_data wait_ssh    wait-ssh.ps1    waits until SSH with the key + sudo work
local_file inventory       Ansible inventory with the fixed internal IPs
terraform_data ansible     run-ansible.ps1 copies ansible/ to the frontend (control node),
                                           waits for the apt lock, runs site.yml
```

`site.yml` only connects roles; each role can be run alone with its tag
(`.\ops.ps1 site -Tags security`):

| Role | Tag | Hosts | What |
|---|---|---|---|
| common | `common` | all | time sync, base packages |
| security | `security` | all | SSH hardening, fail2ban, sysctl, UFW defaults |
| redis | `redis` | backend | Redis, generated password, config |
| backend | `backend` | backend | users, folders, API code, systemd unit, firewall |
| backup | `backup` | backend | backup script, service, daily timer |
| frontend | `frontend` | frontend | nginx site, web page, firewall |
| docker_app | `docker` | all | Docker, my image, hardened container |
| smoke_tests | `smoke` | all | 31 smoke tests |

**GitHub Actions** (`.github/workflows/`):

* `ci.yml` — on every push (GitHub cloud runner): `tofu fmt -check`, `tofu validate`,
  `yamllint`, `ansible-lint`.
* `deploy.yml` — the "one button": *Actions → Deploy SIS → Run workflow*, choose
  `plan / apply / destroy / smoke / restore`. Runs on a self-hosted runner on my laptop
  (VirtualBox is there). The VM password comes from the GitHub Secret `VM_PASSWORD`.

### Self-hosted runner on the laptop (once)

1. GitHub → repository → **Settings → Actions → Runners → New self-hosted runner** → Windows, x64.
2. In PowerShell run the commands GitHub shows there (download into `C:\actions-runner`,
   then `.\config.cmd --url https://github.com/<owner>/<repo> --token <token>`;
   labels: default `self-hosted, Windows, X64`).
3. Start it with **`.\run.cmd`** in my own user session — *not* as a Windows service:
   VirtualBox VMs are registered per user, a service account would not see them.
4. **Settings → Secrets and variables → Actions**:
   secret `VM_PASSWORD` (the VM user password), optional variable `SIS_ROOT` (default `D:\LDOS`).
5. **Actions → Deploy SIS → Run workflow** → choose the action. `destroy` needs `DESTROY`
   typed in the confirmation field.

The runner works in the project folder on the laptop (`SIS_ROOT`), because the OpenTofu
state, the SSH key and the inventory are there and never go to git.

## Smoke tests (31)

| # | Test | # | Test |
|---|---|---|---|
| 1 | time sync on | 17 | backup timer active + enabled |
| 2 | Python requests works | 18 | archive: owner deploy-bot, code + logs + Redis, ≤ 7 |
| 3 | Git installed | 19 | container: restart policy + healthy |
| 4 | deploy-bot in develop-team | 20 | container comes back after a crash |
| 5 | user redis exists | 21 | API comes back after `kill -9` (Restart=always) |
| 6 | permissions 700/700/700/600 | 22 | SSH: keys only, no root, AllowUsers |
| 7 | deploy-bot sudo only restart | 23 | fail2ban jail sshd |
| 8 | excuse-api active + enabled | 24 | UFW default deny, port 5000 not open |
| 9 | main.py running | 25 | container read-only, cap-drop ALL, private port |
| 10 | backend firewall 22 + 8000 | 26 | Redis: password required, localhost only |
| 11 | nginx HTTP 200 | 27 | API own user, systemd exposure < 5 |
| 12 | backend SSH reachable from frontend | 28 | browser path nginx → API → Redis works |
| 13 | index.html + error.log exist | 29 | data written through the site is in Redis |
| 14 | frontend firewall 22 + 80 | 30 | nginx load balances over both containers |
| 15 | container running | 31 | Redis NOT reachable from the other VM |
| 16 | container /health | | |

## Files

| Path | What it is |
|---|---|
| `ops.ps1` | one command for every action (also used by GitHub Actions) |
| `app/` | Flask info service + secure `Dockerfile` (image `mariyaovcharova/sis5-app:1.0`) |
| `ansible/site.yml` | main playbook — only roles |
| `ansible/restore.yml` | recovery playbook |
| `ansible/ansible.cfg` | pipelining, fact cache, task timing |
| `ansible/group_vars/all.yml` | shared variables (users, paths, ports) |
| `ansible/roles/*` | the 8 roles above |
| `tofu/main.tf`, `variables.tf`, `outputs.tf`, `versions.tf` | OpenTofu config |
| `tofu/terraform.tfvars.example` | example settings (the real `terraform.tfvars` is not in git) |
| `tofu/templates/user-data.tftpl` | iso mode: Ubuntu autoinstall |
| `tofu/templates/cidata-*.tftpl` | image mode: cloud-init for a clone |
| `tofu/templates/inventory.tftpl` | Ansible inventory |
| `tofu/scripts/create-vm.ps1`, `destroy-vm.ps1` | VBoxManage: create / delete one VM |
| `tofu/scripts/wait-ssh.ps1` | wait until a new VM is ready |
| `tofu/scripts/run-ansible.ps1` | copy Ansible to the frontend and run it |
| `tofu/scripts/make-base-image.ps1` | make the base ("golden") image once |
| `tofu/scripts/common.ps1` | SSH helpers |
| `SIS5_report.docx` | report of SIS 5 |

Two install modes (`install_mode` in `terraform.tfvars`):

* `iso` — Ubuntu unattended install from the ISO: really from zero, ~20–30 min.
* `image` — **linked clone** of the base image: a VM is created in ~20 s and ready in ~3 min.
  The base image is made once by `make-base-image.ps1`: all updates, the project's packages
  and my Docker image are installed in advance ("baked"), then the VM is generalized
  (machine-id, SSH host keys, cloud-init state removed). It contains **no project settings** —
  users, configs, firewall, secrets are always made by Ansible.

## Run it

Requirements on Windows: VirtualBox 7.2, OpenTofu ≥ 1.6, Windows OpenSSH client.

```powershell
cd sis5\tofu
copy terraform.tfvars.example terraform.tfvars   # ISO path, password, install_mode
cd ..
.\ops.ps1 apply        # everything; ends with the smoke tests
.\ops.ps1 smoke        # only the tests
.\ops.ps1 restore      # recovery from the newest backup
.\ops.ps1 destroy      # delete both VMs
```

Old versions: tag [`sis5`](../../tree/sis5) (SIS 5 as submitted), tag `sis6` (roles, backup,
restore, CI).

# SIS 3 — Installing packages, network, firewall

| Script | VM | What |
|---|---|---|
| [`frontend.sh`](frontend.sh) | VM 1 Frontend | Nginx + UFW (22, 80) |
| [`backend.sh`](backend.sh) | VM 2 Backend | Git from the `git-core` PPA, pip, `requests` + UFW (22, 8000) |
| [`test.sh`](test.sh) | VM 1 Frontend | checks Nginx (`curl`) and the connection to the backend (`nc`) |

```bash
bash frontend.sh      # on the frontend
bash backend.sh       # on the backend
bash test.sh 192.168.0.15
```

## Network

Both VMs had the same IP with NAT (10.0.2.15), so they could not reach each other.
I switched the network adapter to **Bridged** (Сетевой мост):

| VM | IP | Open ports |
|---|---|---|
| VM 1 Frontend | 192.168.0.10 | 22, 80 |
| VM 2 Backend | 192.168.0.15 | 22, 8000 |

```
User from Internet ──port 80──► VM 1 Frontend ──port 8000──► VM 2 Backend
```

## Problems I met

* `apt update`: *Release file is not valid yet* — wrong time on the VM.
  Fix: set the time (`sudo date -s ...`), later NTP (`systemd-timesyncd`).
* `Could not get lock /var/lib/dpkg/lock` — automatic updates were running.
  Fix: wait until they finish (in the final project the script waits for the lock itself).
* The backend was not reachable when the laptop changed Wi-Fi: bridged IPs depend on the
  network. In the final project the VMs use their own internal network
  `10.10.10.0/24` — see [`../final`](../final).

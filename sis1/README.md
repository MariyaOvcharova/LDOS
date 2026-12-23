# SIS 1 — Project introduction, machines provisioning

**Project:** IT Excuse Generator · **Team:** individual project (Mariya Ovcharova)

**Legend.** When servers stop working, DevOps engineers and developers need a fast excuse
for their boss. The project is a small web service that gives a random IT excuse
(for example "It is a DNS problem").

## Architecture (plan)

Two-tier architecture on two virtual machines:

| VM | Software | Role |
|---|---|---|
| VM 1 — Frontend | Nginx | shows the HTML page with the "Generate excuse" button and sends the request to VM 2 |
| VM 2 — Backend | Python API + Redis | takes the request, reads a random excuse from Redis and returns it |

```
User ──HTTP──► VM 1 Frontend (Nginx) ──► VM 2 Backend (Python API) ──► Redis
```

Local setup in VirtualBox, OS: Ubuntu Server LTS (stable, standard for web servers,
big community; Nginx and Redis work well on it).

## Filesystem plan

| Purpose | Path |
|---|---|
| User data (web) | `/var/www/excuse-gen/html` |
| Application code | `/opt/excuse-api/app` |
| Configuration (auto-restart of the API) | `/etc/systemd/system/` |
| Logs | `/var/log/excuse-gen/` |

## Script

[`setup-filesystem.sh`](setup-filesystem.sh) creates these folders and sample files:

```bash
bash setup-filesystem.sh
```

Plan of automation: Bash scripts first, later the application in a Docker container.
This plan is implemented in the final project: [`../final`](../final).

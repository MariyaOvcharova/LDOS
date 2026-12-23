# SIS 2 — Users and permissions

Backend VM (VM 2). Script: [`setup-sis2.sh`](setup-sis2.sh)

```bash
bash setup-sis2.sh
```

## Role table

| Role / user | Description | Standard permissions | Sudo |
|---|---|---|---|
| root / admin (`mariya`) | main system administrator | full access | full (`ALL=(ALL:ALL) ALL`) |
| `redis` | service account for the Redis database | read/write only in `/var/lib/redis` (700), cannot log in (`nologin`) | none |
| `deploy-bot` (group `develop-team`) | automation bot for deploy and backups | `/var/backups/excuse-db` (700) and the code folder `/opt/excuse-api` | only `systemctl restart excuse-api.service` |

Principle of least privilege: every account gets only what its job needs.

## What the script does

1. Creates the group `develop-team`, the users `deploy-bot` and `redis`.
2. Folders with strict permissions: backups and Redis data `700`, only for their owner.
3. SSH folder of deploy-bot: `.ssh` = `700`, `authorized_keys` = `600`.
4. Test application `/opt/excuse-api/app/main.py`.
5. systemd unit `excuse-api.service`: starts on boot (`enable`) and after a crash (`Restart=always`).
6. Limited sudo for deploy-bot in `/etc/sudoers.d/deploy-bot`, checked with `visudo -c`.

Check:

```bash
id deploy-bot
ls -ld /var/backups/excuse-db
systemctl status excuse-api.service
sudo -l -U deploy-bot
```

The same setup is automated later with Ansible: [`../ansible-sis4`](../ansible-sis4)
and the role `backend` in [`../sis5/ansible/roles`](../sis5/ansible/roles).

#!/bin/bash
# SIS 2 - users, groups, permissions, SSH folder and a systemd unit on the backend VM.
# Run on the backend VM as the admin user (mariya):  bash setup-sis2.sh
# The script can be run again: it skips users and groups that already exist.
set -euo pipefail

# 1. Group and users (role table in README.md)
getent group develop-team >/dev/null || sudo groupadd develop-team
id deploy-bot >/dev/null 2>&1 || sudo useradd -m -s /bin/bash deploy-bot
sudo usermod -aG develop-team deploy-bot
# redis: service account, cannot log in, no home, no sudo
id redis >/dev/null 2>&1 || sudo useradd --system --no-create-home --shell /usr/sbin/nologin redis
id deploy-bot

# 2. Folders with strict permissions
# Backups: only deploy-bot
sudo mkdir -p /var/backups/excuse-db
sudo chown -R deploy-bot:deploy-bot /var/backups/excuse-db
sudo chmod 700 /var/backups/excuse-db
# Redis data: only redis
sudo mkdir -p /var/lib/redis
sudo chown -R redis:redis /var/lib/redis
sudo chmod 700 /var/lib/redis
ls -ld /var/backups/excuse-db /var/lib/redis

# 3. SSH folder of deploy-bot for automation (keys only)
sudo mkdir -p /home/deploy-bot/.ssh
sudo touch /home/deploy-bot/.ssh/authorized_keys
sudo chmod 700 /home/deploy-bot/.ssh
sudo chmod 600 /home/deploy-bot/.ssh/authorized_keys
sudo chown -R deploy-bot:deploy-bot /home/deploy-bot/.ssh
sudo ls -la /home/deploy-bot/.ssh

# 4. Application folder and a test backend application
sudo mkdir -p /opt/excuse-api/app
sudo chown -R mariya:mariya /opt/excuse-api

sudo bash -c 'cat > /opt/excuse-api/app/main.py <<PY
import time
while True:
    print("Excuse API is running")
    time.sleep(60)
PY'
sudo chown mariya:mariya /opt/excuse-api/app/main.py

# 5. systemd unit: start on boot, restart after a crash
sudo bash -c 'cat > /etc/systemd/system/excuse-api.service <<UNIT
[Unit]
Description=IT Excuse Generator Backend API
After=network.target

[Service]
User=mariya
WorkingDirectory=/opt/excuse-api/app
ExecStart=/usr/bin/python3 main.py
Restart=always

[Install]
WantedBy=multi-user.target
UNIT'

sudo systemctl daemon-reload
sudo systemctl enable excuse-api.service
sudo systemctl restart excuse-api.service
sudo systemctl status excuse-api.service --no-pager

# 6. Limited sudo for deploy-bot: only restart of the API.
# The rule is checked with visudo before it is installed (a broken sudoers file locks sudo).
echo "deploy-bot ALL=(ALL) NOPASSWD: /usr/bin/systemctl restart excuse-api.service" > /tmp/deploy-bot.sudoers
sudo visudo -cf /tmp/deploy-bot.sudoers
sudo install -m 440 -o root -g root /tmp/deploy-bot.sudoers /etc/sudoers.d/deploy-bot
rm /tmp/deploy-bot.sudoers

echo "SIS 2 setup finished"

#!/bin/bash
# SIS 3 - packages and firewall on VM 1 (Frontend)
# Run on the frontend VM:  bash frontend.sh
set -euo pipefail

# 1. Packages: web server
sudo apt update
sudo apt install -y nginx
systemctl is-active nginx

# 2. Firewall: only SSH (22) and HTTP (80)
sudo ufw allow ssh
sudo ufw allow http
sudo ufw --force enable
sudo ufw status

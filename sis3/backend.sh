#!/bin/bash
# SIS 3 - packages and firewall on VM 2 (Backend)
# Run on the backend VM:  bash backend.sh
set -euo pipefail

# 1. Packages
sudo apt update
# Git from the external PPA (newer version than in Ubuntu)
sudo add-apt-repository -y ppa:git-core/ppa
sudo apt install -y git
git --version
# Python package manager and the requests library for the API
sudo apt install -y python3-pip
pip3 install requests --break-system-packages
python3 -c "import requests; print('requests', requests.__version__)"

# 2. Firewall: only SSH (22) and the API port (8000)
sudo ufw allow ssh
sudo ufw allow 8000/tcp
sudo ufw --force enable
sudo ufw status

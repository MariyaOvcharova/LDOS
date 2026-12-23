#!/bin/bash
# SIS 1 - filesystem plan for the IT Excuse Generator.
# Creates the project folders and empty sample files, then gives them to the current user.
# Run on each VM:  bash setup-filesystem.sh
set -euo pipefail

echo "Starting filesystem setup..."

# User data (web): static HTML and CSS of the site
sudo mkdir -p /var/www/excuse-gen/html
# Application data: Python code of the API
sudo mkdir -p /opt/excuse-api/app
# Logs of the application
sudo mkdir -p /var/log/excuse-gen

# Sample files
sudo touch /var/www/excuse-gen/html/index.html
sudo touch /opt/excuse-api/app/main.py
sudo touch /var/log/excuse-gen/error.log

# The developer (current user) owns the project folders
sudo chown -R "$USER:$USER" /var/www/excuse-gen
sudo chown -R "$USER:$USER" /opt/excuse-api
sudo chown -R "$USER:$USER" /var/log/excuse-gen

echo "Directories created successfully!"

#!/bin/bash
# SIS 3 - test on VM 1 (Frontend): web server works and the backend is reachable.
# Usage:  bash test.sh [backend_ip]     (default 192.168.0.15)
BACKEND_IP="${1:-192.168.0.15}"

echo "Test started"

echo "Checking connection to local web"
curl -I http://localhost

echo "Checking connection to backend ($BACKEND_IP)"
nc -zv "$BACKEND_IP" 22

echo "Test finished"

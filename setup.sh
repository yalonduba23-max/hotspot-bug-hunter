#!/bin/bash
echo "[*] Updating Termux packages..."
pkg update -y && pkg upgrade -y
echo "[*] Installing required tools..."
pkg install iproute2 python wget curl dnsutils grep sed coreutils -y
chmod +x bug-hunter.sh
echo -e "\n\033[0;32m[+] Setup Complete. Run ./bug-hunter.sh\033[0m"

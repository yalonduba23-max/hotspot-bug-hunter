#!/bin/bash

# Colors
G='\033[0;32m'
R='\033[0;31m'
B='\033[0;34m'
Y='\033[1;33m'
NC='\033[0m'

clear
echo -e "${R}"
echo "  ____   ____  __  __ ____   ____   ____ _        _  _____ "
echo " | __ ) / __ \|  \/  | __ ) / __ \ / ___| |      / \|_   _|"
echo " |  _ \| |  | | |\/| |  _ \| |  | | |   | |     / _ \ | |  "
echo " | |_) | |__| | |  | | |_) | |__| | |___| |___ / ___ \| |  "
echo " |____/ \____/|_|  |_|____/ \____/ \____|_____/_/   \_\_|  "
echo -e "          ${Y}BOMBO-CLAT BUG HUNTER: ALL-IN-ONE${NC}"
echo "--------------------------------------------------------"

# --- PHASE 1: PORTAL DETECTION ---
echo -e "${B}[*] Phase 1: Detecting Captive Portal...${NC}"
# Get local IP
LOCAL_IP=$(python3 -c "import socket; s=socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.connect(('8.8.8.8', 80)); print(s.getsockname()[0]); s.close()")

if [ -z "$LOCAL_IP" ]; then echo -e "${R}[!] No WiFi connection detected.${NC}"; exit 1; fi

# Trigger redirect to find domain
REDIRECT_URL=$(curl -s -I http://connectivitycheck.gstatic.com/generate_204 | grep -i "location:" | awk '{print $2}' | tr -d '\r')
DOMAIN=$(echo "$REDIRECT_URL" | awk -F[/:] '{print $4}')

# Fallback to Gateway IP if no domain redirect
if [ -z "$DOMAIN" ]; then
    echo -e "${Y}[!] No redirect domain found. Trying Gateway IP...${NC}"
    SUBNET=$(echo $LOCAL_IP | cut -d. -f1-3)
    for IP in "$SUBNET.1" "$SUBNET.254"; do
        STATUS=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 2 http://$IP)
        if [[ "$STATUS" == "200" || "$STATUS" == "302" ]]; then DOMAIN=$IP; break; fi
    done
fi

if [ -z "$DOMAIN" ]; then echo -e "${R}[!] Failed to locate Portal.${NC}"; exit 1; fi
echo -e "${G}[+] Target Portal: $DOMAIN${NC}"

# --- PHASE 2: EXTRACTION ---
WORK_DIR="audit_$(echo $DOMAIN | sed 's/[^a-zA-Z0-9]/_/g')"
mkdir -p "$WORK_DIR" && cd "$WORK_DIR" || exit

echo -e "${B}[*] Phase 2: Mirroring site and extracting domains...${NC}"
wget --page-requisites --convert-links --no-parent -q "http://$DOMAIN"

# Using your precise regex filter
grep -roP '(?i)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+(com|net|org|io|me|be)' . | \
cut -d: -f2- | \
grep -ivE '\.(jpg|jpeg|png|gif|ico|svg|css|js|mp4|woff|woff2|ttf)$' | \
sort -u > domains.txt

echo -e "${G}[+] Extracted $(wc -l < domains.txt) unique domains.${NC}"

# --- PHASE 3: EMBEDDED PYTHON CHECKER ---
echo -e "${B}[*] Phase 3: Testing VLESS Handshake (web.chomba.tech)...${NC}"

python3 - << 'EOF'
import socket
import ssl
import os

MY_SERVER = "web.chomba.tech"
WS_PATH = "/vless"
PORT = 443

def check_handshake(ip):
    header = (
        f"GET {WS_PATH} HTTP/1.1\r\n"
        f"Host: {MY_SERVER}\r\n"
        f"Upgrade: websocket\r\n"
        f"Connection: Upgrade\r\n"
        f"Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"
        f"Sec-WebSocket-Version: 13\r\n\r\n"
    )
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        sock.settimeout(4)
        context = ssl.create_default_context()
        ssock = context.wrap_socket(sock, server_hostname=MY_SERVER)
        ssock.connect((ip, PORT))
        ssock.send(header.encode())
        res = ssock.recv(1024).decode(errors='ignore')
        ssock.close()
        return ("101" in res, res.splitlines()[0] if res else "No Response")
    except Exception as e:
        return (False, str(e))

if os.path.exists("domains.txt"):
    with open("domains.txt", "r") as f:
        domains = [l.strip() for l in f if l.strip()]
    
    unique_ips = set()
    print(f"\033[0;34m[*] Resolving IPs...\033[0m")
    for d in domains:
        try:
            ip = socket.gethostbyname(d)
            unique_ips.add(ip)
        except: continue
    
    print(f"\033[0;32m[+] Testing {len(unique_ips)} unique IPs...\033[0m")
    
    found = []
    for ip in sorted(unique_ips):
        print(f"\033[0m[~] {ip.ljust(15)} ", end="", flush=True)
        ok, msg = check_handshake(ip)
        if ok:
            print("\033[0;32mCONNECTED (101 OK)\033[0m")
            found.append(ip)
        else:
            print(f"\033[0;31mFAILED ({msg[:20]})\033[0m")
            
    with open("bugshost.txt", "w") as f:
        for ip in found:
            f.write(f"{ip}\n")
EOF

# --- FINAL REPORT ---
echo -e "\n${Y}------------------------------------------------${NC}"
if [ -s "bugshost.txt" ]; then
    echo -e "${G}[✔] BUG HUNT COMPLETE! Working IPs:${NC}"
    cat bugshost.txt
    echo -e "${Y}Saved to: $WORK_DIR/bugshost.txt${NC}"
else
    echo -e "${R}[!] No working bug hosts found.${NC}"
fi
echo -e "${Y}------------------------------------------------${NC}"

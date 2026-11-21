#!/bin/sh
set -eu

mkdir -p /run/clamav /var/lib/clamav
chown -R clamav:clamav /run/clamav /var/lib/clamav

# Trust the ephemeral Cloudflare CA used by the allowlisted HTTPS egress proxy.
if [ -f /etc/cloudflare/certs/cloudflare-containers-ca.crt ]; then
  cp /etc/cloudflare/certs/cloudflare-containers-ca.crt /usr/local/share/ca-certificates/cloudflare-containers-ca.crt
  update-ca-certificates
fi

# Signature updates are required before the scanner becomes healthy.
su -s /bin/sh clamav -c 'freshclam --no-dns --stdout'
su -s /bin/sh clamav -c 'clamd --foreground=true --config-file=/etc/clamav/clamd.conf' &

python3 - <<'PY'
import socket
import sys
import time

for _ in range(90):
    try:
        with socket.create_connection(("127.0.0.1", 3310), timeout=1) as sock:
            sock.sendall(b"zPING\0")
            if b"PONG" in sock.recv(64):
                sys.exit(0)
    except OSError:
        time.sleep(2)
sys.exit("clamd did not become ready")
PY

exec python3 /app/server.py

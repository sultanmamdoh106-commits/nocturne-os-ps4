#!/bin/sh
# install-wine.sh — Nocturne OS (Alpine/PS4)
# Installs Wine + winetricks. Run as root.
set -e
echo "== installing wine =="
apk add --no-cache wine wine-gecko wine-mono winetricks 2>&1 || {
  echo "wine not in repos; trying edge community"
  echo "https://dl-cdn.alpinelinux.org/alpine/edge/community" >> /etc/apk/repositories
  apk update
  apk add --no-cache wine wine-gecko wine-mono winetricks
}
# DXVK (optional, may not exist on Alpine)
apk add --no-cache dxvk 2>/dev/null || echo "dxvk not available; skip"
mkdir -p /opt/nocturne/exe /usr/share/applications
cat > /usr/share/applications/nocturne-wine.desktop <<'EOF'
[Desktop Entry]
Name=Wine (Nocturne)
Comment=Run Windows exe
Exec=/usr/local/bin/nocturne-run-exe %f
Type=Application
MimeType=application/x-ms-dos-executable;application/x-msdownload;
Icon=wine
Categories=System;
EOF
echo "done. Use: nocturne-run-exe file.exe"
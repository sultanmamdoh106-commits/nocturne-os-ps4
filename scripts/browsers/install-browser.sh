#!/bin/sh
# install-browser.sh — install + set default browser
# Usage: install-browser.sh firefox|chromium|brave
case "$1" in
  firefox)
    apk add --no-cache firefox
    ;;
  chromium)
    apk add --no-cache chromium
    ;;
  brave)
    echo "Brave not in Alpine repos; use Flatpak or AppImage"
    ;;
  *)
    echo "supported: firefox, chromium"; exit 1
    ;;
esac
# set default
if command -v xdg-settings >/dev/null 2>&1; then
  xdg-settings set default-web-browser "$(ls /usr/share/applications | grep -i "$1" | head -1)" 2>/dev/null || true
fi
echo "done"
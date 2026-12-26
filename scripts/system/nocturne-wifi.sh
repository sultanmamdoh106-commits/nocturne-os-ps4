#!/bin/sh
# nocturne-wifi — connect the console to Wi-Fi with NetworkManager.
# Usage:
#   nocturne-wifi list
#   nocturne-wifi connect "SSID" "password"
#   nocturne-wifi status
set -u

case "${1:-status}" in
    list)
        nmcli device wifi list 2>/dev/null || iw dev 2>/dev/null || true
        ;;
    connect)
        SSID="${2:-}"
        PASS="${3:-}"
        if [ -z "$SSID" ]; then
            echo "usage: nocturne-wifi connect SSID [password]"
            exit 2
        fi
        if [ -n "$PASS" ]; then
            nmcli device wifi connect "$SSID" password "$PASS"
        else
            nmcli device wifi connect "$SSID"
        fi
        ;;
    status)
        nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status 2>/dev/null || true
        ip -4 -o addr show 2>/dev/null || true
        ;;
    *)
        echo "usage: nocturne-wifi [list|connect SSID [password]|status]"
        exit 2
        ;;
esac
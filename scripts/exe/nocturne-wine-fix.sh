#!/bin/sh
# nocturne-wine-fix — repair the Wine setup on Nocturne OS and test it.
#
# Run as root from a terminal inside the desktop:
#   sh /tmp/nocturne-wine-fix.sh
#
# It fixes the host name, removes the broken prefix, rebuilds it, then tries
# notepad so we can see if Wine shows a window.
set -u

PREFIX=/opt/nocturne/prefixes/default
BOOTLOG=/tmp/wineboot.log
NOTEPADLOG=/tmp/notepad.log

step() { echo; echo "== $*"; }

step "host name"
printf 'nocturne\n' >/etc/hostname 2>/dev/null || true
cat >/etc/hosts <<'EOF'
127.0.0.1 localhost localhost.localdomain nocturne
::1 localhost nocturne
EOF
hostname nocturne 2>/dev/null || true
echo "hostname: $(hostname 2>&1)"
echo "resolve: $(getent hosts "$(hostname)" 2>&1 | head -n 1)"

step "display"
echo "DISPLAY=${DISPLAY:-unset}"
echo "wine: $(wine --version 2>&1)"

step "prefix"
rm -rf "$PREFIX"
mkdir -p "$PREFIX"
echo "prefix: $PREFIX"

export WINEPREFIX="$PREFIX"
export WINEDLLOVERRIDES="mscoree,mshtml="
export LIBGL_ALWAYS_SOFTWARE=1
export WINEDEBUG=-all

step "wineboot -i (about one minute)"
wineboot -i >"$BOOTLOG" 2>&1
echo "wineboot exit=$?"
tail -n 15 "$BOOTLOG"

step "notepad test"
wine notepad.exe >"$NOTEPADLOG" 2>&1 &
sleep 8
if ps -ef 2>/dev/null | grep -q "[n]otepad.exe"; then
    echo "notepad: process is running"
else
    echo "notepad: process NOT running"
fi
tail -n 15 "$NOTEPADLOG"

echo
echo "Done. Send this output."

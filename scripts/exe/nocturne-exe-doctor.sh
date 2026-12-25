#!/bin/sh
# nocturne-exe-doctor — print short facts that explain why an .exe fails.
# It changes nothing. Send the output to get help.
P="${WINEPREFIX:-/opt/nocturne/prefixes/default}"

echo "== wine"
command -v wine || echo "MISSING: wine is not installed"
wine --version 2>&1 | head -1

echo "== prefix"
echo "WINEPREFIX=$P"
[ -d "$P" ] && echo "exists" || echo "MISSING (it is created on the first run)"
touch "$P/.write-test" 2>/dev/null && { echo "writable"; rm -f "$P/.write-test"; } || echo "NOT writable"

echo "== wine libraries"
for f in libwine.so.1 winex11.drv.so winealsa.drv.so; do
    if find /usr/lib -name "$f" 2>/dev/null | head -1 | grep -q .; then
        echo "ok: $f"
    else
        echo "missing: $f"
    fi
done

echo "== graphics"
glxinfo -B 2>/dev/null | grep -Ei 'renderer|OpenGL version' || echo "glxinfo not available"
ls /usr/lib/dri 2>/dev/null | tr '\n' ' '; echo

echo "== memory"
free -m 2>/dev/null | head -2

echo "== last wine log"
tail -20 /tmp/nocturne-exe.log 2>/dev/null || echo "no log yet; run nocturne-run-exe first"
exit 0

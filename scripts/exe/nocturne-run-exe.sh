#!/bin/sh
# nocturne-run-exe — run a Windows .exe with Wine on Nocturne OS.
#
# Usage: nocturne-run-exe /path/to/program.exe
#
# It keeps a log at /tmp/nocturne-exe.log so we can read the errors later.
exe="$1"
[ -z "$exe" ] && { echo "usage: nocturne-run-exe /path/to/program.exe"; exit 1; }
[ ! -f "$exe" ] && { echo "nocturne: file not found: $exe"; exit 1; }

export WINEPREFIX="${WINEPREFIX:-/opt/nocturne/prefixes/default}"
export WINEDLLOVERRIDES="mscoree,mshtml="
export LIBGL_ALWAYS_SOFTWARE=1
export WINEDEBUG="${WINEDEBUG:--all}"

mkdir -p "$WINEPREFIX" 2>/dev/null || true

LOG=/tmp/nocturne-exe.log
{
    echo "== date: $(date)"
    echo "== exe: $exe"
    echo "== prefix: $WINEPREFIX"
    echo "== wine: $(wine --version 2>&1)"
} >"$LOG"

wine "$exe" >>"$LOG" 2>&1
rc=$?
echo "nocturne: wine exit code $rc (log: $LOG)"
exit $rc

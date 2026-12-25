#!/bin/sh
# test-exe.sh — quick test runner
# Usage: test-exe.sh /path/to/file.exe [prefix]
exe="$1"
prefix="${2:-default}"
[ -z "$exe" ] && { echo "exe path required"; exit 1; }
[ ! -f "$exe" ] && { echo "file not found"; exit 1; }
export WINEPREFIX="/opt/nocturne/prefixes/$prefix"
export LIBGL_ALWAYS_SOFTWARE=1
wine "$exe" 2>&1 | tail -20
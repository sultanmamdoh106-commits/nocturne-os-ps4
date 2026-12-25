#!/bin/sh
# nocturne-run-exe — desktop entry handler
exe="$1"
[ -z "$exe" ] && exit 1
export WINEPREFIX="/opt/nocturne/prefixes/default"
export LIBGL_ALWAYS_SOFTWARE=1
exec wine "$exe"
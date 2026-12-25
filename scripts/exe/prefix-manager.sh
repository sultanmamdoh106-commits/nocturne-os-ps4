#!/bin/sh
# prefix-manager.sh — create/list/remove Wine prefixes
# Usage: prefix-manager.sh create|list|remove name
PREFIX_ROOT="${WINEPREFIX_ROOT:-/opt/nocturne/prefixes}"
mkdir -p "$PREFIX_ROOT"
case "$1" in
  create)
    name="${2:-default}"
    p="$PREFIX_ROOT/$name"
    mkdir -p "$p"
    WINEPREFIX="$p" wineboot --init
    echo "created prefix: $p"
    ;;
  list)
    ls -1 "$PREFIX_ROOT"
    ;;
  remove)
    name="$2"
    [ -z "$name" ] && { echo "name required"; exit 1; }
    rm -rf "$PREFIX_ROOT/$name"
    echo "removed: $name"
    ;;
  *)
    echo "usage: $0 create|list|remove [name]"
    ;;
esac
#!/bin/sh
# manage-workspaces.sh — XFCE workspaces helper
# Usage: manage-workspaces.sh add|remove|rename|list|set-count N
case "$1" in
  list)
    xfconf-query -c xfwm4 -p /general/workspace_count 2>/dev/null
    ;;
  set-count)
    n="${2:-4}"
    xfconf-query -c xfwm4 -p /general/workspace_count -s "$n" 2>/dev/null || \
      xfconf-query -c xfwm4 -p /general/workspace_count -n -t int -s "$n"
    ;;
  rename)
    idx="$2"; name="$3"
    [ -z "$idx" ] || [ -z "$name" ] && { echo "usage: rename INDEX NAME"; exit 1; }
    xfconf-query -c xfwm4 -p "/general/workspace_names/workspace$idx" -s "$name" 2>/dev/null || \
      xfconf-query -c xfwm4 -p "/general/workspace_names/workspace$idx" -n -t string -s "$name"
    ;;
  *)
    echo "usage: $0 list|set-count N|rename INDEX NAME"
    ;;
esac
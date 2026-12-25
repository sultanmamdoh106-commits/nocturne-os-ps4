#!/bin/sh
# manage-workspaces.sh — virtual desktops helper (KDE Plasma 6, XFCE fallback)
# Usage: manage-workspaces.sh list | count | set-count N [ROWS] | rename INDEX NAME
#        manage-workspaces.sh switch INDEX
# INDEX starts at 1.

KW=""
for c in kwriteconfig6 kwriteconfig5; do
  command -v "$c" >/dev/null 2>&1 && { KW="$c"; break; }
done

is_kde() { [ -n "$KW" ] && [ -n "$KDE_FULL_SESSION$KDE_SESSION_VERSION" ]; }
is_xfce() { command -v xfconf-query >/dev/null 2>&1; }

kde_count() {
  "$KW" --file kwinrc --group Desktops --key Number --default 1 --print
}

kde_set_count() {
  n="$1"; rows="$2"
  [ -z "$rows" ] && rows=$(kde_count)
  "$KW" --file kwinrc --group Desktops --key Number "$n"
  if [ -n "$rows" ]; then
    "$KW" --file kwinrc --group Desktops --key Rows "$rows"
  fi
  # drop names beyond the new count
  i=$((n + 1))
  while [ "$i" -le 20 ]; do
    "$KW" --file kwinrc --group Desktops --key "Name_$i" --delete
    i=$((i + 1))
  done
  kde_reload
}

kde_rename() {
  "$KW" --file kwinrc --group Desktops --key "Name_$1" "$2"
  kde_reload
}

kde_reload() {
  if command -v qdbus6 >/dev/null 2>&1; then
    qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 && return
  fi
  if command -v qdbus >/dev/null 2>&1; then
    qdbus org.kde.KWin /KWin reconfigure >/dev/null 2>&1 && return
  fi
  echo "note: log out and in to apply the desktop change"
}

kde_switch() {
  if command -v qdbus6 >/dev/null 2>&1; then
    qdbus6 org.kde.KWin /KWin setCurrentDesktop "$1" >/dev/null 2>&1 && return
  fi
  command -v qdbus >/dev/null 2>&1 && \
    qdbus org.kde.KWin /KWin setCurrentDesktop "$1" >/dev/null 2>&1 && return
  echo "cannot switch desktop: qdbus not found"
}

case "$1" in
  list)
    if is_kde; then
      n=$(kde_count)
      i=1
      while [ "$i" -le "$n" ]; do
        name=$("$KW" --file kwinrc --group Desktops --key "Name_$i" --print 2>/dev/null)
        [ -z "$name" ] && name="Desktop $i"
        echo "$i: $name"
        i=$((i + 1))
      done
    elif is_xfce; then
      xfconf-query -c xfwm4 -p /general/workspace_count 2>/dev/null
    else
      echo "no supported desktop found (KDE Plasma or XFCE)"; exit 1
    fi
    ;;
  count|set-count|rename|switch)
    if is_kde; then
      case "$1" in
        count)     kde_count ;;
        set-count) kde_set_count "${2:-4}" "$3" ;;
        rename)
          [ -z "$2" ] || [ -z "$3" ] && { echo "usage: $0 rename INDEX NAME"; exit 1; }
          kde_rename "$2" "$3" ;;
        switch)    kde_switch "${2:-1}" ;;
      esac
    elif is_xfce; then
      case "$1" in
        count|set-count)
          n="${2:-4}"
          xfconf-query -c xfwm4 -p /general/workspace_count -s "$n" 2>/dev/null || \
            xfconf-query -c xfwm4 -p /general/workspace_count -n -t int -s "$n" ;;
        rename)
          [ -z "$2" ] || [ -z "$3" ] && { echo "usage: $0 rename INDEX NAME"; exit 1; }
          xfconf-query -c xfwm4 -p "/general/workspace_names/workspace$2" -s "$3" 2>/dev/null || \
            xfconf-query -c xfwm4 -p "/general/workspace_names/workspace$2" -n -t string -s "$3" ;;
        switch)
          xfwm4-workspace "${2:-1}" 2>/dev/null || wmctrl -s "$((${2:-1} - 1))" 2>/dev/null ;;
      esac
    else
      echo "no supported desktop found (KDE Plasma or XFCE)"; exit 1
    fi
    ;;
  *)
    echo "usage: $0 list|count|set-count N [ROWS]|rename INDEX NAME|switch INDEX"
    ;;
esac

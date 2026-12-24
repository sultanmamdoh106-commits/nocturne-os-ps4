#!/bin/sh
# Nocturne OS session — started by /etc/init.d/S90nocturne on tty1.
# Target display: television, 1920x1080, 10-foot viewing distance.

export PATH=/opt/nocturne/bin:/usr/local/bin:/usr/bin:/bin
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_CACHE_HOME="$HOME/.cache"
export GTK_THEME=Adwaita:dark
export GDK_BACKEND=x11
export NOCTURNE_HOME=/opt/nocturne

# The console must not blank while the desktop is running; the panel dims the
# screen after a long idle time instead (see apps/nocturne_panel.py).
xset s off
xset -dpms
xset s noblank

# Let the driver choose the best HDMI mode; the panel shows what was picked.
xrandr --auto 2>/dev/null || true

# Keyboard repeat tuned for controller-driven navigation.
xset r rate 250 40

# Window manager, then the panel in the foreground so that closing the panel
# ends the session.
openbox --config-file /etc/xdg/openbox/rc.xml &
sleep 1
exec python3 "$NOCTURNE_HOME/apps/nocturne_panel.py"

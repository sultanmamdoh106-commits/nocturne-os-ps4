#!/bin/sh
# nocturne-time — set the console clock and keep it correct.
#
# The PS4 clock can be hours off after a power cut, and the desktop reads it.
# This sets Riyadh time, starts NTP and writes the time back to the RTC.
# Safe to run again.
set -u

ZONE=Asia/Riyadh

ln -sf "/usr/share/zoneinfo/$ZONE" /etc/localtime 2>/dev/null || true
echo "$ZONE" > /etc/timezone 2>/dev/null || true

# Take the time from the RTC first, so the clock is close before the network.
hwclock -s 2>/dev/null || true

rc-update add chronyd default >/dev/null 2>&1 || true
rc-service chronyd start >/dev/null 2>&1 || true

# Step the clock once (a big correction), then chronyd keeps it small.
sleep 2
chronyc -a makestep >/dev/null 2>&1 || true
chronyc -a 'waitsync 10 0.1' >/dev/null 2>&1 || true
hwclock -w 2>/dev/null || true

echo "zone: $ZONE (12-hour display)"
echo "now : $(date '+%Y-%m-%d %I:%M %p')"
chronyc tracking 2>/dev/null | head -3 || true
exit 0

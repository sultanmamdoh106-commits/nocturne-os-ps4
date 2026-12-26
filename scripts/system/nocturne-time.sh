#!/bin/sh
# nocturne-time — set the console clock and keep it correct.
#
# The PS4 has no usable RTC on the Linux side, so the clock is restored from
# /etc/nocturne/last-time first, NTP is tried, and the result is saved again.
# Safe to run again.
set -u

ZONE=Asia/Riyadh

ln -sf "/usr/share/zoneinfo/$ZONE" /etc/localtime 2>/dev/null || true
echo "$ZONE" > /etc/timezone 2>/dev/null || true

mkdir -p /etc/nocturne 2>/dev/null || true

# Restore the last saved time if the clock is still at the epoch.
NOW=$(date +%s 2>/dev/null || echo 0)
if [ "$NOW" -lt 1700000000 ] && [ -f /etc/nocturne/last-time ]; then
    SAVED=$(cat /etc/nocturne/last-time 2>/dev/null || echo "")
    [ -n "$SAVED" ] && date -s "@$SAVED" >/dev/null 2>&1 || true
fi

# Try the RTC as well (works on some boards).
hwclock -s 2>/dev/null || true

rc-update add chronyd default >/dev/null 2>&1 || true
rc-service chronyd start >/dev/null 2>&1 || true

# Step the clock once (a big correction), then wait for sync.
for i in $(seq 1 12); do
    chronyc -a makestep >/dev/null 2>&1 || true
    chronyc -a 'waitsync 5 0.1' >/dev/null 2>&1 && break
    sleep 5
done

hwclock -w 2>/dev/null || true
date +%s > /etc/nocturne/last-time 2>/dev/null || true

echo "zone: $ZONE (12-hour display)"
echo "now : $(date '+%Y-%m-%d %I:%M %p')"
chronyc tracking 2>/dev/null | head -3 || true
exit 0
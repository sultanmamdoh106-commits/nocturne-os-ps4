#!/bin/sh
# tune-ps4.sh — performance tuning for PS4 (shared CPU/GPU memory). Safe to repeat.
if [ -x /usr/local/bin/nocturne-perf ]; then
  /usr/local/bin/nocturne-perf
  echo "tuned"
  exit 0
fi

# swappiness
sysctl -w vm.swappiness=10 >/dev/null 2>&1 || true
mkdir -p /etc/sysctl.d
grep -q '^vm.swappiness' /etc/sysctl.d/99-nocturne.conf 2>/dev/null || \
  echo "vm.swappiness=10" >> /etc/sysctl.d/99-nocturne.conf

# zram (if available)
if [ -e /sys/block/zram0/disksize ] && [ "$(cat /sys/block/zram0/disksize 2>/dev/null)" = "0" ]; then
  echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
  echo 1024M > /sys/block/zram0/disksize 2>/dev/null || true
  mkswap /dev/zram0 >/dev/null 2>&1 || true
  swapon -p 100 /dev/zram0 2>/dev/null || true
fi

# disable heavy services
for s in bluetooth cups; do rc-update del "$s" default 2>/dev/null || true; done

# quiet USB root
mount -o remount,noatime / 2>/dev/null || true

echo "tuned"

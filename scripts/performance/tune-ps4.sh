#!/bin/sh
# tune-ps4.sh — performance tuning for PS4 (shared CPU/GPU memory)
set -e
# swappiness
sysctl -w vm.swappiness=10
echo "vm.swappiness=10" >> /etc/sysctl.d/99-nocturne.conf
# zram (if available)
if [ -e /sys/block/zram0 ]; then
  echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
  echo 512M > /sys/block/zram0/disksize 2>/dev/null || true
  mkswap /dev/zram0 2>/dev/null || true
  swapon /dev/zram0 2>/dev/null || true
fi
# disable heavy services
for s in bluetooth cups; do rc-update del $s default 2>/dev/null || true; done
echo "tuned"
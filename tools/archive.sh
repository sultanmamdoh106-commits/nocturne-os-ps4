#!/usr/bin/env bash
# Create the downloadable source + artifacts archive.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
. "$ROOT/config/nocturne.conf"

NAME="Nocturne-OS-$NOCTURNE_VERSION-src"
OUT="$ROOT/dist/$NAME.tar.gz"
mkdir -p "$ROOT/dist"

# Exclude build intermediates and the archive itself; keep dist/ artifacts.
tar -C "$(dirname "$ROOT")" \
    --exclude='build' \
    --exclude='*.pyc' \
    --exclude='__pycache__' \
    --exclude="$NAME.tar.gz" \
    -czf "$OUT" "$(basename "$ROOT")"

( cd "$(dirname "$OUT")" && sha256sum "$(basename "$OUT")" > "$(basename "$OUT").sha256" )

echo "archive: $OUT"
echo "size   : $(du -h "$OUT" | cut -f1)"
tar -tzf "$OUT" | sed -n '1,20p'
echo "…"
echo "entries: $(tar -tzf "$OUT" | wc -l)"
cat "$OUT.sha256"

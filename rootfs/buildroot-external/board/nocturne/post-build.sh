#!/usr/bin/env bash
# Buildroot post-build: brand the target, add the Nocturne session.
set -euo pipefail

TARGET="$1"
BR2_EXTERNAL="${BR2_EXTERNAL_NOCTURNE_PATH:?}"
PROJECT="$(cd "$BR2_EXTERNAL/../.." && pwd)"
VERSION="$(cat "$PROJECT/VERSION")"

echo "nocturne: branding $TARGET (version $VERSION)"

cat > "$TARGET/etc/os-release" <<EOF
NAME="Nocturne OS"
VERSION="$VERSION (Belize)"
ID=nocturne
ID_LIKE=linux
PRETTY_NAME="Nocturne OS $VERSION"
HOME_URL="https://example.invalid/nocturne"
VARIANT="PlayStation 4 Slim"
EOF
cp "$TARGET/etc/os-release" "$TARGET/usr/lib/os-release"

echo "nocturne" > "$TARGET/etc/hostname"

# Root filesystem is mounted by label; the loader passes root=LABEL=nocturne-root.
cat > "$TARGET/etc/fstab" <<'EOF'
# <device>              <mount>   <type>  <options>            <dump> <pass>
LABEL=nocturne-root     /         ext4    defaults,noatime     0      1
tmpfs                   /tmp      tmpfs   mode=1777,nosuid     0      0
tmpfs                   /run      tmpfs   mode=0755,nosuid     0      0
EOF

# Desktop session lives here; the source tree is the single source of truth.
rm -rf "$TARGET/opt/nocturne"
mkdir -p "$TARGET/opt/nocturne"
cp -a "$PROJECT/desktop/apps" "$PROJECT/desktop/theme" "$PROJECT/desktop/bin" \
      "$TARGET/opt/nocturne/"
cp -a "$PROJECT/desktop/session/.xinitrc" "$TARGET/opt/nocturne/xinitrc"
cp -a "$PROJECT/desktop/openbox" "$TARGET/etc/xdg/openbox"
chmod +x "$TARGET"/opt/nocturne/bin/* "$TARGET"/opt/nocturne/apps/*.py
for entry in "$TARGET"/opt/nocturne/bin/*; do
    ln -sf "/opt/nocturne/bin/$(basename "$entry")" "$TARGET/usr/bin/$(basename "$entry")"
done

# GTK defaults: dark theme, TV-friendly scale, no animations.
mkdir -p "$TARGET/etc/gtk-3.0" "$TARGET/home/nocturne/.config/gtk-3.0"
cat > "$TARGET/etc/gtk-3.0/settings.ini" <<'EOF'
[Settings]
gtk-theme-name=Adwaita
gtk-application-prefer-dark-theme=1
gtk-font-name=DejaVu Sans 13
gtk-icon-theme-name=hicolor
gtk-enable-animations=false
gtk-cursor-theme-size=32
EOF
cp "$TARGET/etc/gtk-3.0/settings.ini" "$TARGET/home/nocturne/.config/gtk-3.0/settings.ini"
cp "$PROJECT/desktop/theme/nocturne.css" "$TARGET/etc/gtk-3.0/nocturne.css"
cp "$PROJECT/desktop/theme/nocturne.css" "$TARGET/home/nocturne/.config/gtk-3.0/gtk.css"

if ! grep -q '^nocturne:' "$TARGET/etc/group" 2>/dev/null; then
    useradd -R "$TARGET" -m -s /bin/sh -G audio,video,input,render,netdev nocturne 2>/dev/null || \
        echo "WARNING: could not create user nocturne (add it manually)" >&2
fi
printf 'nocturne:nocturne\n' | chpasswd -R "$TARGET" 2>/dev/null || \
    echo "NOTE: left the password from BR2_TARGET_GENERIC_ROOT_PASSWD; set the user password on first boot."
echo "nocturne ALL=(ALL) NOPASSWD: ALL" > "$TARGET/etc/sudoers.d/10-nocturne" 2>/dev/null || true
chmod 0440 "$TARGET/etc/sudoers.d/10-nocturne" 2>/dev/null || true

install -D -m 0755 "$BR2_EXTERNAL/board/nocturne/rootfs-overlay/etc/init.d/S90nocturne" \
    "$TARGET/etc/init.d/S90nocturne"

# Runtime configuration the desktop reads (VRAM split shown by the monitor).
mkdir -p "$TARGET/etc/nocturne"
cp "$PROJECT/config/boot/vram.txt" "$TARGET/etc/nocturne/vram.txt"
{
    echo "# Nocturne OS system configuration"
    echo "NOCTURNE_VERSION=$VERSION"
    echo "TARGET=$NOCTURNE_TARGET"
    echo "ROOT_LABEL=$ROOT_LABEL"
} > "$TARGET/etc/nocturne/nocturne.conf"

echo "nocturne: post-build done"

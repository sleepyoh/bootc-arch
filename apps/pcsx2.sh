#!/bin/bash
set -euxo pipefail

# PCSX2 from its official AppImage (latest GitHub release), not in the Arch repos.
# Extracted into /usr/lib so it runs without FUSE.
URL=$(curl -fsSL -H "@$GITHUB_AUTH" https://api.github.com/repos/PCSX2/pcsx2/releases/latest \
    | jq -r '.assets[] | select(.name | test("linux-appimage-x64-Qt\\.AppImage$")) | .browser_download_url')

cd /tmp
curl -fsSL -o pcsx2.AppImage "$URL"
chmod +x pcsx2.AppImage
./pcsx2.AppImage --appimage-extract >/dev/null
rm pcsx2.AppImage

# squashfs-root may be a symlink to the real extracted folder
mv "$(readlink -f squashfs-root)" /usr/lib/pcsx2
rm -f squashfs-root
# Some AppImages store their folders as 0700 (root only): let everyone read them and enter them
chmod -R a+rX /usr/lib/pcsx2

# Launcher, menu entry and icon
cat > /usr/bin/pcsx2 <<'EOF'
#!/bin/sh
exec /usr/lib/pcsx2/AppRun "$@"
EOF
chmod 755 /usr/bin/pcsx2

sed 's/^Exec=pcsx2-qt/Exec=pcsx2/' /usr/lib/pcsx2/net.pcsx2.PCSX2.desktop \
    > /usr/share/applications/net.pcsx2.PCSX2.desktop
install -Dm644 /usr/lib/pcsx2/PCSX2.png /usr/share/pixmaps/PCSX2.png

#!/bin/bash
set -ouex pipefail

# Clean package manager cache
pacman -Scc --noconfirm

# Name and version of this image in os-release (standard fields for image-based systems),
# so the running system shows which build it is: cat /etc/os-release
printf 'IMAGE_ID=%s\nIMAGE_VERSION=%s\n' "$IMAGE_NAME-$FLAVOR" "$(date -u +%Y%m%d.%H%M)" >> /usr/lib/os-release
# The Arch container image has a separate copy in /etc; make it the usual symlink
ln -sf ../usr/lib/os-release /etc/os-release

# Let wheel use sudo
install -Dm440 /dev/stdin /etc/sudoers.d/10-wheel <<'EOF'
%wheel ALL=(ALL:ALL) ALL
EOF

# New users get their home in /var/home (/home is a symlink to it)
sed -i 's|^HOME=.*|HOME=/var/home|' /etc/default/useradd

# On first boot, systemd sees "uninitialized", generates this PC's own machine-id and applies
# the presets (00-bootc-arch.preset from 01systemctl.sh) to every unit. Later boots and bootc
# upgrades keep that ID.
echo "uninitialized" > /etc/machine-id

# Filesystem layout for bootc (same as bootcrew): everything writable lives in /var,
# and the usual top-level directories are symlinks into it.
# shellcheck disable=SC2114 # deleting system directories is the point here
rm -rf /boot /home /root /usr/local /srv /opt /mnt /var \
    /usr/lib/sysimage/log /usr/lib/sysimage/cache/pacman/pkg
mkdir -p /sysroot /boot /usr/lib/ostree /var
ln -sT sysroot/ostree /ostree
ln -sT var/roothome /root
ln -sT var/srv /srv
ln -sT var/opt /opt
ln -sT var/mnt /mnt
ln -sT var/home /home
ln -sT ../var/usrlocal /usr/local

# Create those /var directories at boot
cat > /usr/lib/tmpfiles.d/bootc-base-dirs.conf <<'EOF'
d /var/opt 0755 root root -
d /var/home 0755 root root -
d /var/srv 0755 root root -
d /var/mnt 0755 root root -
d /var/usrlocal 0755 root root -
d /var/roothome 0700 root root -
d /run/media 0755 root root -
EOF

# composefs root, read-only sysroot
printf '[composefs]\nenabled = yes\n[sysroot]\nreadonly = true\n' > /usr/lib/ostree/prepare-root.conf

# Remove menu entries for programs that stay installed but clutter the menu.
# Terminal programs (still run from the terminal):
rm -f /usr/share/applications/btop.desktop \
      /usr/share/applications/htop.desktop
# nvtop: terminal GPU monitor, needed by mission-center for its GPU page
rm -f /usr/share/applications/nvtop.desktop
# Avahi's Zeroconf, SSH and VNC server browsers. They're in avahi-gtk, which only
# remmina pulls in; avahi itself (from libcups, pipewire-pulse, ostree) has no menu
# entries. Flavors without remmina don't have these files, and rm -f skips them.
rm -f /usr/share/applications/avahi-discover.desktop \
      /usr/share/applications/bssh.desktop \
      /usr/share/applications/bvnc.desktop
# Dependencies that can't be removed: v4l-utils (needed by ffmpeg),
# hwloc (onetbb <- libblake3 <- appstream, crun)
rm -f /usr/share/applications/qv4l2.desktop \
      /usr/share/applications/qvidcap.desktop \
      /usr/share/applications/lstopo.desktop

# Remove build leftovers in /run so "bootc container lint" doesn't warn about them.
# /run is empty at boot anyway; tmpfiles.d recreates what's needed.
# .containerenv and secrets are mounted by podman, so leave them.
find /run -mindepth 1 -maxdepth 1 ! -name .containerenv ! -name secrets -exec rm -rf {} +

# Not needed: /tmp is a tmpfs mount in the Containerfile, so it never ends up in the image.
# Uncomment if that mount is ever removed.
#rm -rf /tmp/*

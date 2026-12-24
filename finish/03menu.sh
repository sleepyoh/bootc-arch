#!/bin/bash
set -euxo pipefail

# Remove menu entries for programs that stay installed but clutter the menu, in every flavor.
# After the flavor's packages, so the files are there (rm -f skips the ones a flavor doesn't have).
# A flavor's own (KDE: flavors/kde/03menu.sh) are in the flavor.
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
# hwloc (onetbb <- libblake3 <- appstream, crun), vulkan-tools (zed)
rm -f /usr/share/applications/qv4l2.desktop \
      /usr/share/applications/qvidcap.desktop \
      /usr/share/applications/lstopo.desktop \
      /usr/share/applications/vkcube.desktop \
      /usr/share/applications/vkcubepp.desktop

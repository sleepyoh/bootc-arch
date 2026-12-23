#!/bin/bash
set -euxo pipefail

# Graphical apps from the Arch repos, then apps from apps/.
# After the desktop, so pacman uses what it already has instead of picking something else.
# Nautilus is also the GNOME portal's file chooser.
pacman -S --noconfirm \
    firefox \
    nautilus \
    gvfs-mtp \
    gvfs-smb \
    file-roller \
    loupe \
    drawing \
    papers \
    gnome-text-editor \
    gnome-calculator \
    mission-center \
    pavucontrol \
    vlc \
    vlc-plugins-all \
    steam \
    telegram-desktop \
    code \
    zed \
    obs-studio \
    remmina

# Apps from apps/. My own apps come from my private overlay (see build.sh)
bash /ctx/apps/virtmanager.sh
bash /ctx/apps/pcsx2.sh
bash /ctx/apps/obsvkcapture.sh # needs obs-studio, from the list at the top

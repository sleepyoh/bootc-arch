#!/bin/bash
set -ouex pipefail

# Graphical apps, only from the Arch repos (this flavor runs nothing from apps/).
# After the desktop, so pacman uses what it already has instead of picking something else.
# Nautilus is also the GNOME portal's file chooser.
pacman -S --noconfirm \
    firefox \
    nautilus \
    gvfs-mtp \
    file-roller \
    loupe \
    papers \
    gnome-text-editor \
    gnome-calculator \
    mission-center \
    pavucontrol

#!/bin/bash
set -euxo pipefail

# Graphical apps from the Arch repos. After the desktop, so pacman uses what it already has
# instead of picking something else.
pacman -S --noconfirm \
    firefox \
    vlc \
    vlc-plugins-all \
    steam \
    telegram-desktop \
    code \
    zed \
    mission-center \
    obs-studio \
    remmina \
    distrobox

# Apps from apps/. My own apps come from my private overlay (see build.sh)
bash /ctx/apps/virtmanager.sh
bash /ctx/apps/pcsx2.sh
bash /ctx/apps/mindustry.sh
bash /ctx/apps/obsvkcapture.sh # needs obs-studio, from the list at the top

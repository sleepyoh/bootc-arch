#!/bin/bash
set -ouex pipefail

# Graphical apps from the Arch repos. After the desktop, so pacman uses what it already has
# instead of picking something else.
pacman -S --noconfirm \
    firefox \
    gnome-boxes \
    vlc \
    vlc-plugins-all \
    steam \
    telegram-desktop \
    code \
    mission-center \
    obs-studio \
    remmina

# Needed by my own apps, below
# blacksail, Cryo Shade and drydock. Also brings the Qt that Stresser is built with:
pacman -S --noconfirm \
    pyside6
# blacksail:
pacman -S --noconfirm \
    umu-launcher \
    python-tomli-w \
    cabextract \
    icoutils \
    gamemode \
    lib32-gamemode \
    gamescope

# My own apps
bash /ctx/apps/stresser.sh
bash /ctx/apps/blacksail.sh
#bash /ctx/apps/cryoshade.sh
bash /ctx/apps/drydock.sh

# Other apps
bash /ctx/apps/pcsx2.sh
#bash /ctx/apps/mindustry.sh
bash /ctx/apps/obsvkcapture.sh # needs obs-studio, from the list at the top

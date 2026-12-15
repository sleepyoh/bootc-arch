#!/bin/bash
set -euxo pipefail

# Graphical apps from the Arch repos. After the desktop, so pacman uses what it already has
# instead of picking something else.
#pacman -S --noconfirm \
#    firefox \
#    gnome-boxes \
#    vlc \
#    vlc-plugins-all \
#    steam \
#    telegram-desktop \
#    code \
#    mission-center \
#    obs-studio \
#    remmina

# My own apps. Each script installs what its app needs
#bash /ctx/apps/stresser.sh
#bash /ctx/apps/blacksail.sh
#bash /ctx/apps/cryoshade.sh
#bash /ctx/apps/drydock.sh

# Other apps
#bash /ctx/apps/virtmanager.sh
#bash /ctx/apps/pcsx2.sh
#bash /ctx/apps/mindustry.sh
#bash /ctx/apps/obsvkcapture.sh # needs obs-studio, from the list at the top

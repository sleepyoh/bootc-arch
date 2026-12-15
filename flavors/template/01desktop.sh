#!/bin/bash
set -euxo pipefail

# Install desktop here

# Bluetooth, for machines that have it. The desktop needs its own Bluetooth panel too
# (KDE: bluedevil, GNOME has one built in).
#pacman -S --noconfirm \
#    bluez \
#    bluez-utils
#systemctl enable bluetooth.service

# Install apps here

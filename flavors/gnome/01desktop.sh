#!/bin/bash
set -ouex pipefail

# Minimal GNOME, hand-picked: shell, login screen, settings, terminal,
# file manager. gnome-session, gnome-settings-daemon and xdg-desktop-portal-gnome come with these.
pacman -S --noconfirm \
    gnome-shell \
    gdm \
    gnome-control-center \
    nautilus \
    ptyxis \
    gnome-keyring \
    gvfs-mtp \
    gvfs-smb \
    gnome-backgrounds \
    power-profiles-daemon \
    gnome-browser-connector \
    gnome-extensions-app \
    gnome-shell-extension-appindicator

# Login screen
systemctl enable gdm.service

# Bluetooth. GNOME's Bluetooth panel is built in.
pacman -S --noconfirm \
    bluez \
    bluez-utils
systemctl enable bluetooth.service

# GNOME applications. Papers is the document viewer: Sushi (file previews) needs it anyway.
pacman -S --noconfirm \
    file-roller \
    sushi \
    papers \
    loupe \
    gnome-calculator \
    gnome-weather \
    drawing

#!/bin/bash
set -ouex pipefail

# niri, a scrollable-tiling Wayland compositor, with a small hand-picked desktop around it.
# Everything from the Arch repos. The look and the keys are in files/ (03config.sh).

# The compositor. xwayland-satellite runs X11 apps (niri starts it on its own when it's
# installed). The GNOME portal gives screen sharing and the file chooser, as niri expects
# (niri-portals.conf), the GTK one fills in the rest.
pacman -S --noconfirm \
    niri \
    xwayland-satellite \
    xdg-desktop-portal-gnome \
    xdg-desktop-portal-gtk

# Login screen: greetd with tuigreet, a text greeter on tty1 (config in files/etc/greetd)
pacman -S --noconfirm \
    greetd \
    greetd-tuigreet
systemctl enable greetd.service

# The desktop around niri:
# waybar (bar), fuzzel (launcher and menus), swaync (notifications and their panel),
# swayosd (volume and brightness pop-ups), swaylock and swayidle (lock and idle),
# swaybg (wallpaper), alacritty (terminal), polkit-gnome (password prompts for apps),
# gnome-keyring (saved passwords), cliphist and wl-clipboard (clipboard history),
# nm-applet (Wi-Fi in the tray), brightnessctl and playerctl (laptop and media keys),
# power-profiles-daemon (the bar's power profile button)
pacman -S --noconfirm \
    waybar \
    fuzzel \
    swaync \
    swayosd \
    swaylock \
    swayidle \
    swaybg \
    alacritty \
    polkit-gnome \
    gnome-keyring \
    cliphist \
    wl-clipboard \
    network-manager-applet \
    brightnessctl \
    playerctl \
    power-profiles-daemon \
    xdg-user-dirs

# Look: Nerd Font for the bar's icons, the Arch wallpapers, a dark GTK 3 theme that matches
# libadwaita, Papirus icons, and dconf for the system-wide GTK settings (03config.sh)
pacman -S --noconfirm \
    ttf-jetbrains-mono-nerd \
    archlinux-wallpaper \
    adw-gtk-theme \
    papirus-icon-theme \
    dconf

# Bluetooth. niri has no Bluetooth panel: blueman is one, and its tray icon starts on its own
# (its file in /etc/xdg/autostart, which niri's session runs)
pacman -S --noconfirm \
    bluez \
    bluez-utils \
    blueman
systemctl enable bluetooth.service

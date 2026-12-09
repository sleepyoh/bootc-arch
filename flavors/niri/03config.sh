#!/bin/bash
set -ouex pipefail

# The niri setup: copy files/ (this flavor's own config files) into the image root.
# All of it is system-wide, so every user gets it, and a user's own file in ~/.config wins:
#   /etc/niri/config.kdl             niri: keys, layout, look, what starts with it
#   /etc/xdg/waybar/                 the bar
#   /etc/xdg/fuzzel/fuzzel.ini       the launcher
#   /etc/alacritty/alacritty.toml    the terminal
#   /etc/swaylock/config             the lock screen
#   /etc/greetd/config.toml          the login screen
#   /etc/dconf/                      dark GTK theme, icons and fonts for GTK apps (and Qt apps, see config.kdl)
#   /usr/bin/niri-power-menu         lock, log out, suspend, reboot, power off
#   /usr/bin/niri-grid               quarter tiling (Mod+G)
#   /usr/bin/niri-turbo              the bar's turbo button
#   /usr/lib/tmpfiles.d/niri-turbo.conf  CPU turbo off at boot, wheel may turn it on
cp -avf /ctx/flavor/files/. /
chmod 755 /usr/bin/niri-power-menu /usr/bin/niri-grid /usr/bin/niri-turbo

# Stop on a mistake in niri's config, instead of finding out at the first login
niri validate --config /etc/niri/config.kdl

# Compile the dconf defaults in /etc/dconf/db/local.d
dconf update

# Unlock the keyring with the login password (greetd's PAM file, from the package)
cat >> /etc/pam.d/greetd <<'EOF'
auth       optional     pam_gnome_keyring.so
session    optional     pam_gnome_keyring.so auto_start
EOF

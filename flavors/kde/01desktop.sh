#!/bin/bash
set -ouex pipefail

# Minimal Plasma, hand-picked: shell, settings, terminal, file manager
pacman -S --noconfirm \
    plasma-desktop \
    plasma-login-manager \
    systemsettings \
    konsole \
    dolphin \
    kscreen \
    plasma-pa \
    plasma-nm \
    powerdevil \
    kde-gtk-config \
    breeze-gtk \
    xdg-desktop-portal-kde \
    kwallet-pam \
    polkit-kde-agent \
    plasma-browser-integration \
    plasma-workspace-wallpapers

# Login screen
systemctl enable plasmalogin.service

# Remove the Baloo file indexer. The baloo package itself stays (Dolphin and Plasma link
# against its library), but its indexer daemon goes. Same as removing kf6-baloo-file on Fedora.
rm -f /usr/lib/kf6/baloo_file \
      /usr/lib/kf6/baloo_file_extractor \
      /usr/lib/kf6/baloo_idle_monitor \
      /etc/xdg/autostart/baloo_file.desktop \
      /usr/lib/systemd/user/kde-baloo.service \
      /usr/lib/systemd/user/kde-baloo-idle-monitor.service \
      /usr/share/dbus-1/services/org.kde.baloo.service \
      /usr/share/dbus-1/services/org.kde.baloo_idle_monitor.service
# ...and switch indexing off, so System Settings > Search shows it as off
install -Dm644 /dev/stdin /etc/xdg/baloofilerc <<'EOF'
[Basic Settings]
Indexing-Enabled=false
EOF

# KDE applications
pacman -S --noconfirm \
    gwenview \
    kcalc \
    ark \
    kate \
    spectacle \
    tesseract-data-eng \
    tesseract-data-swe \
    ktorrent \
    okular \
    kolourpaint \
    krita \
    kdenlive

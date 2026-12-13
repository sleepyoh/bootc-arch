#!/bin/bash
set -ouex pipefail

# Graphical apps from the Arch repos, then my own apps from apps/.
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
    obs-studio \
    remmina

# virt-manager for VMs, with QEMU and UEFI firmware (it doesn't pull them in itself).
# dnsmasq runs the default NAT network, swtpm gives VMs a TPM.
# libvirt's daemons start on demand from their sockets (the -ro and -admin sockets come along).
pacman -S --noconfirm \
    virt-manager \
    qemu-desktop \
    edk2-ovmf \
    dnsmasq \
    swtpm
systemctl enable virtqemud.socket virtnetworkd.socket virtstoraged.socket
# Start the default NAT network along with libvirt (same as virsh net-autostart default)
ln -s ../default.xml /etc/libvirt/qemu/networks/autostart/default.xml

# Needed by my own apps, below
# blacksail and drydock. Also brings the Qt that Stresser is built with:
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
bash /ctx/apps/drydock.sh

# Other apps
bash /ctx/apps/pcsx2.sh
bash /ctx/apps/obsvkcapture.sh # needs obs-studio, from the list at the top

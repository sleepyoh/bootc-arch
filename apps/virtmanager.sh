#!/bin/bash
set -ouex pipefail

# virt-manager for VMs, with QEMU and UEFI firmware (it doesn't pull them in itself).
# dnsmasq runs the default NAT network, swtpm gives VMs a TPM.
pacman -S --noconfirm \
    virt-manager \
    qemu-desktop \
    edk2-ovmf \
    dnsmasq \
    swtpm

# libvirt's daemons start on demand from their sockets (the -ro and -admin sockets come along)
systemctl enable virtqemud.socket virtnetworkd.socket virtstoraged.socket

# Start the default NAT network along with libvirt (same as virsh net-autostart default)
ln -s ../default.xml /etc/libvirt/qemu/networks/autostart/default.xml

#!/bin/bash
set -euxo pipefail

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

# swtpm keeps the certificates for the VMs' TPMs here. The package ships the folder, but /var is
# emptied at the end of the build, so create it at boot (without it, a VM with a TPM can't start).
echo 'd /var/lib/swtpm-localca 0750 tss root -' > /usr/lib/tmpfiles.d/swtpm-localca.conf

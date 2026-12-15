#!/bin/bash
set -ouex pipefail

# base-devel: gcc, make, patch, pkgconf, file, which and the rest of the usual build tools.
# zram-generator: compressed swap in RAM (config in system_files/usr/lib/systemd/zram-generator.conf).
# openssh: in a VM, systemd-ssh-generator serves sshd over vsock (just run-vm, just ssh).
# sshd.service itself stays disabled, so nothing listens on the network.
# efibootmgr and mokutil: Secure Boot (finish/03secureboot.sh). install-shim adds the firmware boot
# entry with efibootmgr; mokutil enrolls the key (mokutil --import) and shows the state (--sb-state).
# tpm2-tss and tpm2-tools: unlocking the disk with the TPM (systemd-cryptenroll --tpm2-device).
# dracut only adds its tpm2-tss module (TPM libraries and cryptsetup's TPM token plugin in the
# initramfs) when tpm2-tools' `tpm2` binary is there; without it the initramfs can't use the TPM.

# Move pacman's state from /var to /usr/lib/sysimage. /var isn't part of the image,
# so the package database has to live in /usr with the rest of the OS (same as bootcrew).
# These are the three paths pacman.conf has under /var: DBPath, CacheDir and LogFile.
mkdir -p /usr/lib/sysimage/lib /usr/lib/sysimage/cache/pacman /usr/lib/sysimage/log
mv -v /var/lib/pacman /usr/lib/sysimage/lib/pacman
mv -v /var/cache/pacman/pkg /usr/lib/sysimage/cache/pacman/pkg
mv -v /var/log/pacman.log /usr/lib/sysimage/log/pacman.log
# Uncomment those three lines in pacman.conf with the new paths, and drop DownloadUser
# (pacman's download sandbox user), same as bootcrew
sed -i -e "/= *\/var/ s/^#//" -e "s@= */var@= /usr/lib/sysimage@g" -e "/DownloadUser/d" /etc/pacman.conf

# The Arch container image skips man pages, docs and locales (NoExtract). Install them.
sed -i 's/^[[:space:]]*NoExtract/#&/' /etc/pacman.conf

# Enable multilib (32-bit libraries for Steam and games).
# The Arch container image's pacman.conf has no [multilib] section at all, so add it.
if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
    printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >> /etc/pacman.conf
fi

# Reinstall glibc to get the locale files the container image left out (generated in 04settings.sh)
pacman -Syu --noconfirm glibc

# Base system: kernel, firmware, bootc runtime dependencies and filesystem tools
pacman -S --noconfirm \
    base \
    base-devel \
    linux \
    linux-firmware \
    amd-ucode \
    intel-ucode \
    dracut \
    ostree \
    skopeo \
    podman \
    bubblewrap \
    btrfs-progs \
    e2fsprogs \
    xfsprogs \
    dosfstools \
    dbus \
    dbus-glib \
    glib2 \
    shadow \
    sudo \
    openssh \
    zram-generator \
    efibootmgr \
    mokutil \
    tpm2-tss \
    tpm2-tools

# Fonts
pacman -S --noconfirm \
    noto-fonts \
    noto-fonts-emoji \
    adobe-source-code-pro-fonts

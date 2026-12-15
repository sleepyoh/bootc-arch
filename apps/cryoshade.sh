#!/bin/bash
set -ouex pipefail

# Cryo Shade (my own settings program for the Cryo Shade mouse) built with the PKGBUILD in its
# GitHub repo, which packages the latest commit, same as blacksail. The package includes the udev
# rule that lets the logged-in user configure the mouse. pacman installs what it depends on (pyside6).

# makepkg refuses to run as root: use a temporary system user that may only run pacman
useradd -r -m -d /tmp/cryo-shade builder
echo 'builder ALL=(root) NOPASSWD: /usr/bin/pacman' > /etc/sudoers.d/90-builder

cd /tmp/cryo-shade
sudo -u builder git clone --depth 1 https://github.com/sleepyoh/cryo-shade.git
cd cryo-shade/packaging/arch
sudo -u builder makepkg --syncdeps --rmdeps --noconfirm

# makepkg also builds a -debug package, not needed
rm -f ./*-debug-*.pkg.tar.zst
pacman -U --noconfirm ./*.pkg.tar.zst

# Clean up the builder user
cd /
rm /etc/sudoers.d/90-builder
userdel -r builder

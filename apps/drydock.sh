#!/bin/bash
set -ouex pipefail

# drydock (my own update app for this image) built with the PKGBUILD in its GitHub repo, which
# packages the latest commit, same as blacksail. pacman installs what it depends on (pyside6 and more).

# makepkg refuses to run as root: use a temporary system user that may only run pacman
useradd -r -m -d /tmp/drydock builder
echo 'builder ALL=(root) NOPASSWD: /usr/bin/pacman' > /etc/sudoers.d/90-builder

cd /tmp/drydock
sudo -u builder git clone --depth 1 https://github.com/sleepyoh/drydock.git
cd drydock/packaging/arch
# --nocheck: the tests need a Qt display, which the build container doesn't have
sudo -u builder makepkg --syncdeps --rmdeps --noconfirm --nocheck

# makepkg also builds a -debug package, not needed
rm -f ./*-debug-*.pkg.tar.zst
pacman -U --noconfirm ./*.pkg.tar.zst

# Clean up the builder user
cd /
rm /etc/sudoers.d/90-builder
userdel -r builder

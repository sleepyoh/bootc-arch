#!/bin/bash
set -ouex pipefail

# blacksail (my own Wine prefix manager on umu-launcher and GE-Proton, replaces Bottles) built
# with the PKGBUILD in its GitHub repo, which builds the latest commit, so every image build
# packages it fresh and pacman owns the files. pacman installs what the package depends on;
# base-devel and git are already in the image. makepkg installs the Python build tools and
# removes them again.

# makepkg refuses to run as root: use a temporary system user that may only run pacman
useradd -r -m -d /tmp/blacksail builder
echo 'builder ALL=(root) NOPASSWD: /usr/bin/pacman' > /etc/sudoers.d/90-builder

cd /tmp/blacksail
sudo -u builder git clone --depth 1 https://github.com/sleepyoh/blacksail.git
cd blacksail/packaging/arch
# --nocheck: the tests need a Qt display, which the build container doesn't have
sudo -u builder makepkg --syncdeps --rmdeps --noconfirm --nocheck

# makepkg also builds a -debug package, not needed
rm -f ./*-debug-*.pkg.tar.zst
pacman -U --noconfirm ./*.pkg.tar.zst

# Its optional dependencies, all used here: the window (pyside6), winetricks (cabextract), game
# icons (icoutils), and the GameMode and Gamescope toggles. MangoHud is in base/03cli.sh.
pacman -S --noconfirm --needed \
    pyside6 \
    cabextract \
    icoutils \
    gamemode \
    lib32-gamemode \
    gamescope

# Clean up the builder user
cd /
rm /etc/sudoers.d/90-builder
userdel -r builder

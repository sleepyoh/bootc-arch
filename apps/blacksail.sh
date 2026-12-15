#!/bin/bash
set -ouex pipefail

# blacksail (my own Wine prefix manager on umu-launcher and GE-Proton, replaces Bottles), built
# from the PKGBUILD in its GitHub repo, which packages the latest commit.
# --nocheck: the tests need a Qt display, which the build container doesn't have
bash /ctx/apps/makepkg.sh https://github.com/sleepyoh/blacksail.git packaging/arch --nocheck

# Its optional dependencies, all used here: the window (pyside6), winetricks (cabextract), game
# icons (icoutils), and the GameMode and Gamescope toggles. MangoHud is in base/03cli.sh.
pacman -S --noconfirm --needed \
    pyside6 \
    cabextract \
    icoutils \
    gamemode \
    lib32-gamemode \
    gamescope

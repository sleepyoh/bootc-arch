#!/bin/bash
set -euxo pipefail

# Cryo Shade (my own settings program for the Cryo Shade mouse), built from the PKGBUILD in its
# GitHub repo, which packages the latest commit. The package includes the udev rule that lets
# the logged-in user configure the mouse.
bash /ctx/apps/makepkg.sh https://github.com/sleepyoh/cryo-shade.git packaging/arch

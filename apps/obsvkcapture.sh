#!/bin/bash
set -ouex pipefail

# obs-vkcapture (OBS game capture for Vulkan/OpenGL games) and its 32-bit hook
# (lib32-obs-vkcapture, from the same PKGBUILD), built from the AUR. Exception to "AUR last":
# it isn't in the Arch repos and its AUR maintainers are trusted. Needs obs-studio.
bash /ctx/apps/makepkg.sh https://aur.archlinux.org/obs-vkcapture.git .

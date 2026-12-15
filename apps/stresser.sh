#!/bin/bash
set -ouex pipefail

# Stresser (my own CPU/GPU stress test and monitor) built with the PKGBUILD in its GitHub repo,
# which packages the latest commit against the image's current Qt, same as blacksail. makepkg
# installs qt6-base to build it, and pacman keeps it as the package's dependency.

# makepkg refuses to run as root: use a temporary system user that may only run pacman
useradd -r -m -d /tmp/stresser builder
echo 'builder ALL=(root) NOPASSWD: /usr/bin/pacman' > /etc/sudoers.d/90-builder

cd /tmp/stresser
sudo -u builder git clone --depth 1 https://github.com/sleepyoh/stresser.git
cd stresser/packaging/arch
sudo -u builder makepkg --syncdeps --rmdeps --noconfirm

# makepkg also builds a -debug package, not needed
rm -f ./*-debug-*.pkg.tar.zst
pacman -U --noconfirm ./*.pkg.tar.zst

# Clean up the builder user
cd /
rm /etc/sudoers.d/90-builder
userdel -r builder

# Let wheel read RAPL energy counters (package and core) so Stresser can show package power
# without root. Root-only by default because of PLATYPUS (CVE-2020-8694), so the stresser
# package only ships this rule commented out; this image opts in, accepted on a single-user PC.
install -Dm644 /dev/stdin /usr/lib/udev/rules.d/70-rapl.rules <<'RULE'
ACTION=="add", SUBSYSTEM=="powercap", KERNEL=="intel-rapl:*", RUN+="/usr/bin/chgrp wheel /sys%p/energy_uj", RUN+="/usr/bin/chmod g+r /sys%p/energy_uj"
RULE

#!/bin/bash
set -ouex pipefail

# Not an app: builds and installs a package from a PKGBUILD in a git repo, for the app scripts
# that build one (stresser.sh, drydock.sh, obsvkcapture.sh, ...). Every build fetches the
# PKGBUILD fresh, so the image always gets what the repo has now.
#
#   bash /ctx/apps/makepkg.sh <git repo> <folder of the PKGBUILD in it> [makepkg options]
#
# pacman then owns the files, and installs what the package depends on. base-devel and git
# are already in the image (base/01base.sh, base/03cli.sh).
repo=$1
folder=$2
shift 2

# makepkg refuses to run as root: use a temporary system user that may only run pacman
useradd -r -m -d /tmp/makepkg builder
echo 'builder ALL=(root) NOPASSWD: /usr/bin/pacman' > /etc/sudoers.d/90-builder

cd /tmp/makepkg
sudo -u builder git clone --depth 1 "$repo" repo
cd "repo/$folder"
# --syncdeps installs the build dependencies, --rmdeps removes them again after the build
sudo -u builder makepkg --syncdeps --rmdeps --noconfirm "$@"

# makepkg also builds -debug packages, not needed
rm -f ./*-debug-*.pkg.tar.zst
pacman -U --noconfirm ./*.pkg.tar.zst

# Remove the builder user again, and its home with the build
cd /
rm /etc/sudoers.d/90-builder
userdel -r builder

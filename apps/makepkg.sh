#!/bin/bash
set -euxo pipefail

# Not an app: builds and installs a package from a PKGBUILD in a git repo (fetched fresh every
# build), for the app scripts that build one. pacman owns the files and installs its dependencies.
#
#   bash /ctx/apps/makepkg.sh <git repo> <folder of the PKGBUILD in it> [makepkg options]
repo=$1
folder=$2
shift 2

# makepkg refuses to run as root: use a temporary system user that may only run pacman
useradd -r -m -d /tmp/makepkg builder
echo 'builder ALL=(root) NOPASSWD: /usr/bin/pacman' > /etc/sudoers.d/90-builder

# Private repos (my own apps): if the build has local copies of the owner's repos (/private, see
# build.sh), git reads https://github.com/<owner>/<repo> from /private/<repo> instead, both for
# the clone below and for the PKGBUILD's own git source. So scripts and PKGBUILDs keep their
# GitHub URLs, written without .git (then git finds a bare <repo>.git as well as a working clone
# <repo>), and the build needs no token. The copies belong to another user: safe.directory.
if [[ -d /private ]]; then
    sudo -u builder git config --global "url./private/.insteadOf" "https://github.com/${GITHUB_REPO%%/*}/"
    sudo -u builder git config --global --add safe.directory '*'
fi

cd /tmp/makepkg
sudo -u builder git clone --depth 1 "$repo" repo
cd "repo/$folder"
# --syncdeps installs the build dependencies, --rmdeps removes them again after the build.
# makepkg ignores the user's git config unless told: MAKEPKG_GIT_CONFIG (for /private above)
sudo -u builder MAKEPKG_GIT_CONFIG=/tmp/makepkg/.gitconfig makepkg --syncdeps --rmdeps --noconfirm "$@"

# makepkg also builds -debug packages, not needed
rm -f ./*-debug-*.pkg.tar.zst
pacman -U --noconfirm ./*.pkg.tar.zst

# Remove the builder user again, and its home with the build
cd /
rm /etc/sudoers.d/90-builder
userdel -r builder

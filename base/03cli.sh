#!/bin/bash
set -euxo pipefail

# CLI tools
pacman -S --noconfirm \
    flatpak \
    fastfetch \
    toolbox \
    just \
    tmux \
    yt-dlp \
    traceroute \
    nmap \
    htop \
    btop \
    jre-openjdk \
    gdu \
    fish \
    lolcat \
    cowsay \
    cmatrix \
    github-cli \
    jq \
    shellcheck \
    7zip \
    unrar \
    mangohud \
    lib32-mangohud \
    git \
    rsync \
    less \
    man-db \
    man-pages \
    nano \
    wget \
    unzip \
    unarchiver \
    zip \
    tree \
    bc \
    time \
    bash-completion \
    fzf \
    bind \
    whois \
    openbsd-netcat \
    mtr \
    ethtool \
    smartmontools \
    nvme-cli \
    exfatprogs \
    sshfs \
    compsize \
    wl-clipboard \
    alsa-utils \
    imagemagick

# bootfetch (my own fetch tool for this image), built from the PKGBUILD in its repo, which packages
# the latest commit. Needs only Python
bash /ctx/apps/makepkg.sh https://github.com/sleepyoh/bootfetch packaging/arch

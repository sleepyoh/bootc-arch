#!/bin/bash
set -euxo pipefail

# Dash to Dock and Blur My Shell, not in the Arch repos: the latest release of each from GitHub,
# the same zip extensions.gnome.org serves. Installed for all users, but off until turned on
# in Extensions.
install_extension() {
    local repo=$1 asset=$2
    local url uuid
    url=$(curl -fsSL -H "@$GITHUB_AUTH" "https://api.github.com/repos/$repo/releases/latest" \
        | jq -r --arg name "$asset" '.assets[] | select(.name == $name) | .browser_download_url')
    curl -fsSL -o /tmp/extension.zip "$url"
    uuid=$(unzip -p /tmp/extension.zip metadata.json | jq -r .uuid)
    unzip -q /tmp/extension.zip -d "/usr/share/gnome-shell/extensions/$uuid"
    rm /tmp/extension.zip
    chmod -R a+rX "/usr/share/gnome-shell/extensions/$uuid"
    # The extension loads its settings from its own schemas/ and fails to start without
    # gschemas.compiled there, which the release zip doesn't ship
    glib-compile-schemas "/usr/share/gnome-shell/extensions/$uuid/schemas"
    # Also the system copy, for gsettings and dconf defaults (compiled below)
    install -m644 "/usr/share/gnome-shell/extensions/$uuid"/schemas/*.gschema.xml /usr/share/glib-2.0/schemas/
}

install_extension micheleg/dash-to-dock 'dash-to-dock@micxgx.gmail.com.zip'
install_extension aunetx/blur-my-shell 'blur-my-shell@aunetx.shell-extension.zip'

glib-compile-schemas /usr/share/glib-2.0/schemas

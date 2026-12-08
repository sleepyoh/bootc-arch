#!/bin/bash
set -euo pipefail

# Copy every repository-defined Flatpak group into the image. The lyd command
# discovers these files at runtime, so adding a new group needs no code change.
destination=/usr/share/lyd/flatpak-groups
install -d "$destination"

shopt -s nullglob
for group in /ctx/flatpak_groups/*.txt; do
    name=${group##*/}
    name=${name%.txt}
    [[ "$name" =~ ^[a-zA-Z0-9_-]+$ ]] || {
        echo "Invalid Flatpak group filename: $group" >&2
        exit 1
    }
    install -m 0644 "$group" "$destination/$name.txt"
done

#!/bin/bash
set -euo pipefail

# Builds the installer ISO. Runs inside a privileged Arch Linux container (just installer::iso):
# /src is this repo (read-only), /out the output folder. mkarchiso needs root and loop devices.

# settings.env: the image name, registries, keyboard
set -a
# shellcheck source=../settings.env
source /src/settings.env
set +a

pacman -Syu --noconfirm --needed archiso jq

# --- The profile, with the values from settings.env filled in ---
profile=/profile
cp -a /src/installer/profile "$profile"
grep -rl '@IMAGE_NAME@' "$profile" | xargs sed -i "s|@IMAGE_NAME@|$IMAGE_NAME|g"

etc="$profile/airootfs/etc"

# Console keyboard and font: the same as the installed system's initramfs, so a disk passphrase
# is typed the same way at install and at unlock
printf 'KEYMAP=%s\nFONT=%s\n' "$CONSOLE_KEYMAP" "$CONSOLE_FONT" > "$etc/vconsole.conf"

# A plain HTTP registry: let podman in the live system pull from it (as base/04settings.sh)
if [[ "$REGISTRY_INSECURE" == "true" ]]; then
    install -Dm644 /dev/stdin "$etc/containers/registries.conf.d/50-local-registry.conf" <<EOF
[[registry]]
location = "$REGISTRY"
insecure = true
EOF
fi

# Signed images only, as on the installed system (base/04settings.sh): podman in the live system
# refuses our images unless they're signed with the key in cosign.pub. Every image in the home
# registry, and each flavor's repository on ghcr.io. Under its own name: containers-common owns
# policy.json, and pacman refuses to install over a file that's already there. The installer copies
# it over policy.json before it pulls.
keypath=/usr/share/pki/containers/$IMAGE_NAME.pub
install -Dm644 /src/cosign.pub "$profile/airootfs$keypath"
owner=${GITHUB_REPO%%/*}
scopes=()
if [[ -n "$REGISTRY" ]]; then
    scopes+=("$REGISTRY")
fi
for dir in /src/flavors/*/; do
    flavor=$(basename "$dir")
    [[ "$flavor" == template ]] && continue
    scopes+=("ghcr.io/${owner,,}/${IMAGE_NAME,,}-${flavor,,}")
done
# Arch's stock policy.json (accept everything else), plus our rules
policy='{"default": [{"type": "insecureAcceptAnything"}],
         "transports": {"docker-daemon": {"": [{"type": "insecureAcceptAnything"}]}}}'
for scope in "${scopes[@]}"; do
    policy=$(jq --arg scope "$scope" --arg key "$keypath" '.transports.docker[$scope] = [{
            type: "sigstoreSigned", keyPath: $key, signedIdentity: {type: "matchRepository"}}]' <<<"$policy")
done
install -Dm644 /dev/stdin "$etc/containers/$IMAGE_NAME-policy.json" <<<"$policy"
{
    echo "docker:"
    for scope in "${scopes[@]}"; do
        printf '  %s:\n    use-sigstore-attachments: true\n' "$scope"
    done
} | install -Dm644 /dev/stdin "$etc/containers/registries.d/$IMAGE_NAME.yaml"

# The installer's settings and image list: every flavor (a folder in flavors/, except template),
# each from the registry in settings.env and from ghcr.io, where GitHub Actions pushes it. The
# installed system updates from the one picked.
ghcr="ghcr.io/${GITHUB_REPO%%/*}"
ghcr=${ghcr,,}
{
    printf 'IMAGE_NAME=%q\n' "$IMAGE_NAME"
    echo 'IMAGES=('
    for dir in /src/flavors/*/; do
        flavor=$(basename "$dir")
        [[ "$flavor" == template ]] && continue
        case "$flavor" in
            kde) title="KDE Plasma" ;;
            gnome) title="GNOME" ;;
            *) title=${flavor^} ;;
        esac
        image="$IMAGE_NAME-$flavor"
        # The ISO GitHub Actions builds (and publishes) only lists GitHub: the home registry is
        # only reachable at home
        if [[ "${GITHUB_ACTIONS:-}" != true ]]; then
            printf '    %q\n' "$title (home registry)|$REGISTRY/$image:latest"
        fi
        printf '    %q\n' "$title (GitHub)|$ghcr/$image:latest"
    done
    echo ')'
} > "$etc/installer.conf"
cat "$etc/installer.conf"

# --- The ISO ---
rm -rf /out/work
mkarchiso -v -w /out/work -o /out "$profile"
rm -rf /out/work

# Secure Boot: shim in front, systemd-boot and a UKI signed. Only with the stick's own signing key
# (secureboot.sh explains why it isn't the image's). Fedora's shim is in /shim-stage/shim: the
# Containerfile's shim stage, mounted by the justfile
iso=$(ls -t /out/*.iso | head -1)
if [[ -f /src/secureboot/installer.key ]]; then
    bash /src/installer/secureboot.sh "$iso" /shim-stage/shim
else
    echo "No secureboot/installer.key: the ISO is unsigned and needs Secure Boot off"
fi
if [[ -n "${HOST_UID:-}" ]]; then
    chown "$HOST_UID:$HOST_UID" /out/*.iso
fi
ls -lh /out/*.iso

#!/bin/bash
set -euo pipefail

# How podman and bootc treat this project's registries, from settings.env. One script for both
# the image (base/04settings.sh) and the installer stick (installer/build.sh), so they follow the
# same rules:
#   - REGISTRY_INSECURE=true: pull from REGISTRY over plain HTTP, without TLS
#   - signed images only: our images must be signed with the key in cosign.pub ("just push" and
#     the GitHub build sign them). For REGISTRY that's every image in it; on ghcr.io only our
#     flavors' repos, since everyone else's images are there too. Other images and registries
#     are accepted unchecked, as before.
#
#   registries.sh <root> <policy file> <flavor>...
#
# <root> is the file system to write into. <policy file> is where under it the signature policy
# goes: this system's own /etc/containers/policy.json (from containers-common, accepts anything)
# plus our rules. Needs settings.env loaded (exported) and jq.

root=$1
policy=$2
shift 2
(($#)) || { echo "registries.sh: no flavors given" >&2; exit 1; }

if [[ "$REGISTRY_INSECURE" == "true" ]]; then
    install -Dm644 /dev/stdin "$root/etc/containers/registries.conf.d/50-local-registry.conf" <<EOF
[[registry]]
location = "$REGISTRY"
insecure = true
EOF
fi

# The public key, next to this script in the repo
keypath=/usr/share/pki/containers/$IMAGE_NAME.pub
install -Dm644 "$(dirname "$(realpath "$0")")/cosign.pub" "$root$keypath"

# Where our images are: the home registry, and each flavor's repo on ghcr.io
# (ghcr.io names are lowercase; the GitHub build lowercases them too)
owner=${GITHUB_REPO%%/*}
scopes=()
if [[ -n "$REGISTRY" ]]; then
    scopes+=("$REGISTRY")
fi
for flavor in "$@"; do
    scopes+=("ghcr.io/${owner,,}/${IMAGE_NAME,,}-${flavor,,}")
done

# matchRepository: cosign signs the repository and digest, not the tag (latest, a date)
json=$(cat /etc/containers/policy.json)
for scope in "${scopes[@]}"; do
    json=$(jq --arg scope "$scope" --arg key "$keypath" '.transports.docker[$scope] = [{
            type: "sigstoreSigned", keyPath: $key, signedIdentity: {type: "matchRepository"}}]' <<<"$json")
done
install -Dm644 /dev/stdin "$root$policy" <<<"$json"

# Without this, podman and bootc never look for cosign's signatures (sha256-<digest>.sig tags)
{
    echo "docker:"
    for scope in "${scopes[@]}"; do
        printf '  %s:\n    use-sigstore-attachments: true\n' "$scope"
    done
} | install -Dm644 /dev/stdin "$root/etc/containers/registries.d/$IMAGE_NAME.yaml"

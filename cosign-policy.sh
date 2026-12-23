#!/bin/bash
set -euo pipefail

# The rule that podman and bootc only take our images signed with cosign (keys/cosign.pub), for the
# image (base/04settings.sh) and the installer stick (installer/build.sh) alike:
#   - signed: everything in REGISTRY, and on ghcr.io our flavors' repos (everyone else's are there
#     too). Other images are accepted unchecked, so podman and toolbox can pull anything; bootc gets
#     a stricter policy made from this one, which refuses them (base/05bootc.sh)
#   - also, with REGISTRY_INSECURE=true: REGISTRY over plain HTTP
#
#   cosign-policy.sh <root> <policy file> <flavor>...
#
# Writes into <root>. The policy file is containers-common's policy.json plus our rules. The other
# files go to /usr/share/containers, where podman, skopeo and bootc read their defaults; a file of
# the same name in /etc/containers overrides them.
# Needs settings.env loaded (exported) and jq.

root=$1
policy=$2
shift 2
(($#)) || { echo "cosign-policy.sh: no flavors given" >&2; exit 1; }

if [[ "$REGISTRY_INSECURE" == "true" ]]; then
    install -Dm644 /dev/stdin "$root/usr/share/containers/registries.conf.d/50-local-registry.conf" <<EOF
[[registry]]
location = "$REGISTRY"
insecure = true
EOF
fi

# The public key, in keys/ next to this script in the repo
keypath=/usr/share/pki/containers/$IMAGE_NAME.pub
install -Dm644 "$(dirname "$(realpath "$0")")/keys/cosign.pub" "$root$keypath"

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
json=$(cat /usr/share/containers/policy.json)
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
} | install -Dm644 /dev/stdin "$root/usr/share/containers/registries.d/$IMAGE_NAME.yaml"

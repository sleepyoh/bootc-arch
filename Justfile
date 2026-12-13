set dotenv-filename := "settings.env"
set dotenv-load
set unstable # for image() below

image_name := env("IMAGE_NAME")
github_repo := env("GITHUB_REPO")
image_desc := env("IMAGE_DESC")
default_tag := env("DEFAULT_TAG")
default_flavor := env("DEFAULT_FLAVOR")
registry := env("REGISTRY")
registry_insecure := env("REGISTRY_INSECURE")
vm_cid := "4242" # vsock address of the test VM

# Without a terminal, sudo asks for the password in a dialog
export SUDO_ASKPASS := env("SSH_ASKPASS", "")

# Each flavor's image is <name>-<flavor>, e.g. bootc-arch-kde
image(flavor) := image_name + "-" + flavor

# The installer ISO: just installer::iso (installer/justfile). Optional (mod?), so this
# Justfile still works in a copy of the repo without the installer/ folder
mod? installer

[private]
default:
    @just --list --unsorted

# Build a flavor (a folder in flavors/)
[group('Image')]
build flavor=default_flavor tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    labels=()
    label() { labels+=(--label "org.opencontainers.image.$1=$2"); }
    if [[ -z "$(git status -s)" ]]; then
        sha=$(git rev-parse --short HEAD)
        repo="{{ github_repo }}"
        label documentation "https://raw.githubusercontent.com/$repo/$sha/README.md"
        label source "https://github.com/$repo/blob/$sha/Containerfile"
        label url "https://github.com/$repo/tree/$sha"
        label version "{{ tag }}.$(date +%Y%m%d)-$sha"
    fi
    label created "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    label description "{{ image_desc }}"
    label title "{{ image(flavor) }}"
    label vendor "{{ replace_regex(github_repo, '/.*', '') }}"
    # GitHub Actions sets GITHUB_TOKEN: the build uses it for the GitHub API (see build.sh)
    secrets=()
    if [[ -n "${GITHUB_TOKEN:-}" ]]; then
        secrets=(--secret id=github_token,env=GITHUB_TOKEN)
    fi
    # The Secure Boot signing key (finish/03secureboot.sh): GitHub Actions passes it as MOK_KEY,
    # locally it's secureboot/MOK.key (just secureboot-key). Without it the image is unsigned.
    if [[ -n "${MOK_KEY:-}" ]]; then
        secrets+=(--secret id=mok_key,env=MOK_KEY)
    elif [[ -f secureboot/MOK.key ]]; then
        secrets+=(--secret id=mok_key,src=secureboot/MOK.key)
    else
        echo "No secureboot/MOK.key: building an unsigned image (Secure Boot must be off)"
    fi
    # Every flavor's name, for the signature policy (base/04settings.sh): the build only sees its own folder
    flavors=$(ls flavors | grep -vx template | tr '\n' ' ')
    podman build "${labels[@]}" "${secrets[@]}" --build-arg "FLAVOR={{ flavor }}" \
        --build-arg "FLAVORS=$flavors" --pull=newer \
        --tag "{{ image(flavor) }}:{{ tag }}" --file Containerfile .

# Build without the cache, to get the newest packages and apps
[group('Image')]
build-fresh flavor=default_flavor tag=default_tag:
    BUILDAH_LAYERS=false {{ just_executable() }} build "{{ flavor }}" "{{ tag }}"

# Make the Secure Boot key pair: secureboot/MOK.key (secret, gitignored) and MOK.crt (commit it)
[group('Image')]
secureboot-key:
    #!/usr/bin/env bash
    set -euo pipefail
    [[ ! -e secureboot/MOK.key ]] || { echo "secureboot/MOK.key already exists" >&2; exit 1; }
    mkdir -p secureboot
    # Valid for 100 years: firmware doesn't check the dates, and a new key means enrolling it again
    openssl req -new -x509 -newkey rsa:2048 -nodes -sha256 -days 36500 \
        -subj "/CN={{ image_name }} Secure Boot/" -addext "extendedKeyUsage=codeSigning" \
        -keyout secureboot/MOK.key -out secureboot/MOK.crt
    chmod 600 secureboot/MOK.key
    echo "Keep a copy of secureboot/MOK.key somewhere safe, and add it as the MOK_KEY secret on GitHub"

# Split the built image into small layers, so updates download less
[group('Image')]
rechunk flavor=default_flavor tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    # localhost/: a bare name also matches a copy pulled from the registry, if this PC has one
    image="localhost/{{ image(flavor) }}:{{ tag }}"
    # Rechunking changes the files' modification times, so a UKI's digest wouldn't match anymore
    if podman run --rm --network=none "$image" sh -c 'ls /boot/EFI/Linux/*.efi' >/dev/null 2>&1; then
        echo "$image already has a UKI (just uki): rebuild it instead of rechunking it again" >&2
        exit 1
    fi
    old_id=$(podman images -q --no-trunc "$image")
    # drydock shows what's new in an image from these two labels
    version=$(podman run --rm --network=none "$image" sh -c '. /etc/os-release; echo "$IMAGE_VERSION"')
    packages=$(podman run --rm --network=none "$image" sh -c 'pacman -Q; bootc --version' | gzip -9 | base64 -w0)
    export CHUNKAH_CONFIG_STR=$(podman inspect "$image")
    podman run --rm --log-driver=none --mount=type=image,src="$image",target=/chunkah \
        -e CHUNKAH_CONFIG_STR quay.io/coreos/chunkah:latest build \
        --verbose --compressed --max-layers 128 --prune /sysroot/ \
        --label ostree.commit- --label ostree.final-diffid- \
        --label "bootc-arch.image-version=$version" --label "bootc-arch.packages=$packages" \
        --tag "$image" | podman load
    # Remove the image from before rechunking, now untagged. Only that one: a prune would
    # also remove the cached bootc-builder stage, and the next build would compile bootc again.
    # Skipped if chunkah produced the exact same image (rechunking an already rechunked one).
    # Only cleanup, so it never fails the recipe: if the old image still has another tag or a
    # container, it stays, and a later push still runs.
    if [[ "$(podman images -q --no-trunc "$image")" != "$old_id" ]]; then
        podman rmi "$old_id" 2>/dev/null || echo "Kept the image from before rechunking ($old_id): still in use"
    fi
    # Then the signed UKI, which has to come after rechunking
    {{ just_executable() }} uki "{{ flavor }}" "{{ tag }}"

# Move the kernel and initramfs into a signed UKI (Containerfile.uki). just rechunk runs it at its
# end. Needs the Secure Boot key; without it the image keeps its kernel and initramfs (Type 1).
[group('Image')]
uki flavor=default_flavor tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    image="localhost/{{ image(flavor) }}:{{ tag }}"
    if [[ -n "${MOK_KEY:-}" ]]; then
        secrets=(--secret id=mok_key,env=MOK_KEY)
    elif [[ -f secureboot/MOK.key ]]; then
        secrets=(--secret id=mok_key,src=secureboot/MOK.key)
    else
        echo "No secureboot/MOK.key: no UKI, the image keeps its kernel and initramfs"
        exit 0
    fi
    if podman run --rm --network=none "$image" sh -c 'ls /boot/EFI/Linux/*.efi' >/dev/null 2>&1; then
        echo "$image already has a UKI"
        exit 0
    fi
    # The image from before stays as the new one's base layers, untagged: nothing to remove
    podman build "${secrets[@]}" --pull=never --build-arg IMAGE="$image" \
        --tag "$image" --file Containerfile.uki .

# Push the built image to the local registry, as latest and today's date, and sign it with
# cosign.key. Installed systems only take signed images (base/04settings.sh).
[group('Image')]
push flavor=default_flavor tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    repo="{{ registry }}/{{ image(flavor) }}"
    digestfile=$(mktemp)
    # bootc's composefs backend can only pull the OCI format
    for push_tag in latest "$(date +%Y%m%d)"; do
        podman push --tls-verify={{ if registry_insecure == "true" { "false" } else { "true" } }} --format oci \
            --digestfile "$digestfile" "localhost/{{ image(flavor) }}:{{ tag }}" "$repo:$push_tag"
    done
    if [[ ! -f cosign.key ]]; then
        echo "No cosign.key: the pushed image is unsigned" >&2
        exit 0
    fi
    # Both tags are the same image, so one signature covers them. Same cosign version as
    # .github/workflows/build.yml: v3's signatures can't be read by podman and bootc yet
    # (containers/container-libs#388). --tlog-upload=false: nothing goes to the public transparency
    # log, which checking against the key doesn't need. --user 0: cosign's image runs as a non-root
    # user, which couldn't read cosign.key (mode 600); label=disable: SELinux (a Fedora build server)
    # would block the container from reading it too.
    # Pinned by digest, not only the tag: this container gets the key, so a replaced tag mustn't reach it.
    podman run --rm --network=host --user 0 --security-opt label=disable -e COSIGN_PASSWORD= \
        -v "$PWD/cosign.key:/cosign.key:ro" \
        ghcr.io/sigstore/cosign/cosign:v2.6.3@sha256:4bedb8de1c5c1abd8dea60de704ba449402d238623fa8bb33d2ccaa9beffcbf5 \
        sign -y --key /cosign.key --tlog-upload=false \
        {{ if registry_insecure == "true" { "--allow-http-registry --allow-insecure-registry" } else { "" } }} \
        "$repo@$(cat "$digestfile")"
    rm "$digestfile"

# Install the built image to bootable.img, for testing in a VM
[group('Virtual Machine')]
disk-image flavor=default_flavor tag=default_tag: (_root-image image(flavor) tag) && (_install image(flavor) tag "bootable.img")
    rm -rf bootable.img* bootable.qcow2
    fallocate -l 30G bootable.img

# Convert bootable.img to bootable.qcow2 for GNOME Boxes
[group('Virtual Machine')]
qcow2:
    qemu-img convert -p -O qcow2 bootable.img bootable.qcow2

# Boot bootable.img in a VM
[group('Virtual Machine')]
run-vm ram="6G":
    #!/usr/bin/env bash
    set -euo pipefail
    # SSH key only for this VM (gitignored)
    if [[ ! -f .vm-ssh/id_ed25519 ]]; then
        mkdir -p .vm-ssh
        ssh-keygen -q -t ed25519 -N "" -C "{{ image_name }}-vm" -f .vm-ssh/id_ed25519
    fi
    # Secure Boot off: systemd-vmspawn's firmware has no Microsoft keys, so shim couldn't start
    systemd-vmspawn -M {{ image_name }} --console=gui --secure-boot=no --cpus=4 --ram={{ ram }} \
        --network-user-mode --vsock=yes --vsock-cid={{ vm_cid }} --pass-ssh-key=no \
        --set-credential=ssh.ephemeral-authorized_keys-all:"$(cat .vm-ssh/id_ed25519.pub)" \
        -i ./bootable.img

# SSH into the running VM as root, or run a command in it: just ssh 'cmd'
[group('Virtual Machine')]
[positional-arguments]
ssh *ARGS:
    ssh -i .vm-ssh/id_ed25519 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR root@vsock/{{ vm_cid }} "$@"

# Make an install image for a real disk: a new file of the disk's exact size in bytes
[group('Install')]
install-image img size flavor=default_flavor tag=default_tag: (_root-image image(flavor) tag) && (_install image(flavor) tag img)
    @test ! -e "{{ img }}" || { echo "{{ img }} already exists; remove it first" >&2; exit 1; }
    truncate -s "{{ size }}" "{{ img }}"

# Copy the image to root's podman storage, where bootc install needs it.
# Must be an oci-archive: bootc can't install from docker-archive (composefs/composefs-rs#452).
[private]
_root-image image tag:
    #!/usr/bin/env bash
    set -euo pipefail
    image="localhost/{{ image }}:{{ tag }}"
    id=$(podman image inspect --format '{{{{.Id}}' "$image")
    sudo podman image exists "$id" || podman save --format oci-archive "$image" | sudo podman load
    sudo podman tag "$id" "$image" # the archive has no name; this also fails if the copy isn't this image
    sudo podman image prune --force

# Install the image to a disk file. The installed system updates from the registry in settings.env.
[private]
_install image tag img:
    #!/usr/bin/env bash
    set -euo pipefail
    file="/data/$(basename "{{ img }}")"
    run() {
        sudo podman run --rm --privileged --pid=host --security-opt label=type:unconfined_t \
            -v /var/lib/containers:/var/lib/containers -v /dev:/dev \
            -v "$(dirname "$(realpath "{{ img }}")"):/data" \
            "localhost/{{ image }}:{{ tag }}" "$@"
    }
    run bootc install to-disk --composefs-backend --bootloader systemd --filesystem ext4 --wipe \
        --via-loopback "$file" --target-imgref "{{ registry }}/{{ image }}:latest"
    # shim in front of systemd-boot, for Secure Boot. No firmware boot entry: a new disk starts
    # its fallback loader, EFI/BOOT/BOOTX64.EFI, which is shim
    run bash -c '
        set -euo pipefail
        loop=$(losetup -fP --show "$1")
        trap "umount /tmp/esp 2>/dev/null || true; losetup -d $loop" EXIT
        # The EFI partition, by its type (blkid -p reads it from the disk: no udev in here)
        for part in "$loop"p*; do
            [[ "$(blkid -p -s PART_ENTRY_TYPE -o value "$part")" == c12a7328-f81f-11d2-ba4b-00a0c93ec93b ]] && esp=$part
        done
        mkdir -p /tmp/esp
        mount "$esp" /tmp/esp
        /usr/libexec/install-shim /tmp/esp' _ "$file"

# Check the Justfile's syntax
[group('GitHub Actions')]
check:
    just --unstable --fmt --check -f Justfile

# A flavor's image name (the default flavor's if none is given)
[group('GitHub Actions')]
image_name flavor=default_flavor:
    @echo "{{ image(flavor) }}"

[group('GitHub Actions')]
generate-default-tag:
    @echo "{{ default_tag }}"

# List the tags to publish an image as
[group('GitHub Actions')]
generate-build-tags image=image(default_flavor) tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    date=$(date +%Y%m%d)
    tags="$date {{ tag }} {{ tag }}-$date"
    if [[ -z "$(git status -s)" ]]; then
        sha=$(git rev-parse --short HEAD)
        tags="{{ tag }}-$sha {{ tag }}-$date-$sha $date-$sha $tags"
    fi
    echo "$tags"

# Replace an image's tags with new ones
[group('GitHub Actions')]
tag-images image=image(default_flavor) tag=default_tag tags="":
    #!/usr/bin/env bash
    set -euo pipefail
    # Before untagging: with no new tags the image would be left without any
    [[ "{{ tags }}" == *[![:space:]]* ]] || { echo "tag-images: no tags given" >&2; exit 1; }
    id=$(podman inspect --format '{{{{.Id}}' "{{ image }}:{{ tag }}")
    podman untag "$id"
    for tag in {{ tags }}; do
        podman tag "$id" "{{ image }}:$tag"
    done

#!/bin/bash
set -euxo pipefail

# Everything Secure Boot needs in the image, in one place. Run by the Containerfile's sign stage,
# after build.sh:
#
#   sign.sh <output folder>   writes into it what the image gets (the image copies the folder in):
#     usr/lib/shim/shimx64.efi, mmx64.efi   Fedora's shim and MokManager (the Containerfile's shim stage)
#     usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed   systemd-boot, signed with our key
#     usr/lib/shim/MOK.der                  our certificate, for enrolling the key
#
# The chain (shim, systemd-boot, UKI) is in docs/security.md. install-shim puts these files on the
# EFI partition. Without the key nothing is written: the image is unsigned and needs Secure Boot off.
#
# Gets the key (the build secret mok_key, keys/MOK.key) instead of build.sh, which runs code from
# outside the Arch repos as root (AUR packages through makepkg, upstream releases). That keeps the
# key away from code that grabs secrets while it runs; not from code that leaves something in the
# image, since this runs the image's own programs (docs/security.md, "How it's sealed").
#
# The kernel is deliberately NOT signed on its own: it would boot with any initramfs and command
# line, getting around the sealed UKI, and a signature can't be taken back (short of a new key on
# every PC). So an image from "just build", before just uki, only boots with Secure Boot off.
# The UKI is signed later, by just uki (Containerfile.uki), with the same key.

out=${1:?Usage: sign.sh <output folder>}
key=/run/secrets/mok_key
cert=/ctx/keys/MOK.crt
boot=/usr/lib/systemd/boot/efi/systemd-bootx64.efi

mkdir -p "$out"
if [[ ! -s "$key" ]]; then
    echo "No Secure Boot key (keys/MOK.key): the image is unsigned, Secure Boot must be off"
    exit 0
fi
# Signed with a key whose certificate isn't keys/MOK.crt, nothing would boot
if [[ "$(openssl pkey -in "$key" -pubout)" != "$(openssl x509 -in "$cert" -noout -pubkey)" ]]; then
    echo "keys/MOK.key doesn't belong to keys/MOK.crt" >&2
    exit 1
fi

# sbsigntools only in this throwaway stage. The finished image has no package cache folder
mkdir -p /usr/lib/sysimage/cache/pacman/pkg
pacman -S --noconfirm --needed sbsigntools

# systemd-boot: "bootctl install" and "bootctl update" use the .signed file when there is one
install -d "$out${boot%/*}"
sbsign --key "$key" --cert "$cert" --output "$out$boot.signed" "$boot"
sbverify --cert "$cert" "$out$boot.signed"

# shim: shimx64.efi starts grubx64.efi next to it (install-shim copies systemd-boot there),
# mmx64.efi is MokManager, the screen that enrolls the key
install -Dm644 -t "$out/usr/lib/shim" /ctx/shim/shimx64.efi /ctx/shim/mmx64.efi

# The certificate, for enrolling it: mokutil --import /usr/lib/shim/MOK.der (secureboot-enroll).
# Only in a signed image: install-shim and secureboot-enroll take it as the sign that it is one
openssl x509 -in "$cert" -outform DER -out "$out/usr/lib/shim/MOK.der"

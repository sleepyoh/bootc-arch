#!/bin/bash
set -euxo pipefail

# Signs systemd-boot with our Secure Boot key, so shim starts it, and adds our certificate for
# enrolling the key. Run by the Containerfile's sign stage, after build.sh:
#
#   sign.sh <output folder>   writes usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed and
#                             usr/lib/shim/MOK.der into it; the image copies them in
#
# The only step of the image build that gets the key (the build secret mok_key, secureboot/MOK.key).
# build.sh runs code from outside the Arch repos as root (AUR packages through makepkg, upstream
# releases): any of it could read a key mounted there and sign boot files that every machine with
# the key enrolled accepts, until a new key is enrolled on each of them.
#
# The kernel is deliberately NOT signed on its own: it would boot with any initramfs and command
# line, getting around the sealed UKI, and a signature can't be taken back (short of a new key on
# every PC). So an image from "just build", before just uki, only boots with Secure Boot off.
# The UKI is signed later, by just uki (Containerfile.uki), with the same key.

out=${1:?Usage: sign.sh <output folder>}
key=/run/secrets/mok_key
cert=/ctx/secureboot/MOK.crt
boot=/usr/lib/systemd/boot/efi/systemd-bootx64.efi

mkdir -p "$out"
if [[ ! -s "$key" ]]; then
    echo "No Secure Boot key (secureboot/MOK.key): the image is unsigned, Secure Boot must be off"
    exit 0
fi
# Signed with a key whose certificate isn't secureboot/MOK.crt, nothing would boot
if [[ "$(openssl pkey -in "$key" -pubout)" != "$(openssl x509 -in "$cert" -noout -pubkey)" ]]; then
    echo "secureboot/MOK.key doesn't belong to secureboot/MOK.crt" >&2
    exit 1
fi

# sbsigntools only in this throwaway stage. The finished image has no package cache folder
mkdir -p /usr/lib/sysimage/cache/pacman/pkg
pacman -S --noconfirm --needed sbsigntools

# systemd-boot: "bootctl install" and "bootctl update" use the .signed file when there is one
install -d "$out${boot%/*}"
sbsign --key "$key" --cert "$cert" --output "$out$boot.signed" "$boot"
sbverify --cert "$cert" "$out$boot.signed"

# The certificate, for enrolling it: mokutil --import /usr/lib/shim/MOK.der (secureboot-enroll).
# Only in a signed image: install-shim and secureboot-enroll take it as the sign that it is one
install -d "$out/usr/lib/shim"
openssl x509 -in "$cert" -outform DER -out "$out/usr/lib/shim/MOK.der"

#!/bin/bash
set -euo pipefail

# Makes the ISO start with Secure Boot on, the same way as the installed system: shim (signed by
# Microsoft) starts systemd-boot and the kernel, both signed with our key (secureboot/MOK.key).
# Repacks the ISO mkarchiso made, as the Arch wiki describes ("Unified Extensible Firmware
# Interface/Secure Boot", ISO repacking): the files are replaced both in the EFI partition, which
# firmware boots, and in the ISO 9660 file system.
#
# On a PC that doesn't know our key yet, shim opens MokManager: "Enroll key from disk", then
# MOK.cer on the stick. That one step also covers the installed system, signed with the same key.
#
# Runs in build.sh's container, after mkarchiso: secureboot.sh <ISO> <folder with Fedora's shim>

iso=$1
shim=$2
key=/src/secureboot/MOK.key
cert=/src/secureboot/MOK.crt
# install_dir and arch in profiledef.sh: where the kernel is, on both file systems
kernel=arch/boot/x86_64/vmlinuz-linux

pacman -S --noconfirm --needed sbsigntools libisoburn mtools

work=$(mktemp -d)
cd "$work"
# gpt_part2_efi.img is the EFI partition (FAT); the El Torito catalog points at the same partition
osirrox -indev "$iso" -extract_boot_images ./ \
    -extract /EFI/BOOT/BOOTx64.EFI systemd-boot.efi \
    -extract "/$kernel" vmlinuz
efi=gpt_part2_efi.img
[[ -f "$efi" ]] || { echo "No EFI partition found in $iso" >&2; exit 1; }

# shim starts grubx64.efi next to it: systemd-boot under shim's fixed name. mmx64.efi is MokManager
sbsign --key "$key" --cert "$cert" --output grubx64.efi systemd-boot.efi
sbsign --key "$key" --cert "$cert" --output vmlinuz.signed vmlinuz
cp "$shim/shimx64.efi" BOOTx64.EFI
cp "$shim/mmx64.efi" mmx64.efi
openssl x509 -in "$cert" -outform DER -out MOK.cer

chmod u+w "$efi"
mcopy -o -i "$efi" BOOTx64.EFI grubx64.efi mmx64.efi ::/EFI/BOOT/
mcopy -o -i "$efi" vmlinuz.signed "::/$kernel"
mcopy -o -i "$efi" MOK.cer ::/

# -boot_image any replay keeps the ISO's boot setup, with the changed EFI partition in place
xorriso -indev "$iso" -outdev "$iso.new" \
    -map BOOTx64.EFI /EFI/BOOT/BOOTx64.EFI \
    -map grubx64.efi /EFI/BOOT/grubx64.efi \
    -map mmx64.efi /EFI/BOOT/mmx64.efi \
    -map vmlinuz.signed "/$kernel" \
    -map MOK.cer /MOK.cer \
    -boot_image any replay \
    -append_partition 2 0xef "$efi"
mv "$iso.new" "$iso"

cd /
rm -rf "$work"
echo "Secure Boot: $iso starts shim, systemd-boot and the kernel are signed"

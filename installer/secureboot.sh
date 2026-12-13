#!/bin/bash
set -euo pipefail

# Makes the ISO start with Secure Boot on, the same way as the installed system: shim (signed by
# Microsoft) starts systemd-boot, which starts a UKI, both signed with the stick's own key
# (secureboot/installer.key, made by "just installer::key"). Repacks the ISO mkarchiso made, as the Arch wiki describes ("Unified
# Extensible Firmware Interface/Secure Boot", ISO repacking): the files are replaced both in the
# EFI partition, which firmware boots, and in the ISO 9660 file system.
#
# The UKI holds the live system's kernel, initramfs and command line, signed together. The kernel
# is not signed on its own: it would boot with any initramfs (see finish/03secureboot.sh). One boot
# entry, which also writes to the serial port (the command line can't be changed at boot, so the
# separate entry for VM tests is folded into this one).
#
# Its own key, not the system's (MOK.key): the stick logs in root by itself. PCR 7 records which
# certificate approved the boot, not what booted, so a stick signed with the system's key gives the
# same PCR 7 as the installed system, and from its root shell the TPM unlocks a disk enrolled with
# tpm-enroll (tested: replay the os-separator into PCR 0 and 7, then systemd-cryptsetup attach).
# With its own certificate, PCR 7 differs and the TPM refuses.
#
# On a PC that doesn't know the keys yet, shim opens MokManager: "Enroll key from disk", then
# installer.cer on the stick to start it, and MOK.cer, for the installed system, the same way.
#
# Runs in build.sh's container, after mkarchiso: secureboot.sh <ISO> <folder with Fedora's shim>

iso=$1
shim=$2
key=/src/secureboot/installer.key
cert=/src/secureboot/installer.crt
# The installed system's certificate, on the stick only to be enrolled from it
system_cert=/src/secureboot/MOK.crt
# install_dir and arch in profiledef.sh: where the kernel is, on both file systems
boot=arch/boot/x86_64
# The boot entries from profile/efiboot: the first one becomes the UKI, the serial one goes
entry=loader/entries/01-installer.conf
serial=loader/entries/02-installer-serial.conf

pacman -S --noconfirm --needed sbsigntools systemd-ukify libisoburn mtools

work=$(mktemp -d)
cd "$work"
# gpt_part2_efi.img is the EFI partition (FAT); the El Torito catalog points at the same partition.
# BOOTx64.EFI with a small x: mkarchiso's spelling, and the ISO's own file system cares about case.
# install-shim writes BOOTX64.EFI: on FAT, where firmware looks, both are the same file.
osirrox -indev "$iso" -extract_boot_images ./ \
    -extract /EFI/BOOT/BOOTx64.EFI systemd-boot.efi \
    -extract "/$boot/vmlinuz-linux" vmlinuz \
    -extract "/$boot/initramfs-linux.img" initramfs.img \
    -extract "/$entry" entry.conf
efi=gpt_part2_efi.img
[[ -f "$efi" ]] || { echo "No EFI partition found in $iso" >&2; exit 1; }

# The UKI, with the command line from the boot entry (mkarchiso filled in the ISO's UUID there),
# plus the serial console. tty0 last, so the screen stays the main console
options=$(sed -n 's/^options[[:space:]]*//p' entry.conf)
[[ -n "$options" ]] || { echo "No options line in $entry" >&2; exit 1; }
ukify build --linux vmlinuz --initrd initramfs.img \
    --cmdline "$options console=ttyS0,115200 console=tty0" \
    --signtool sbsign --secureboot-private-key "$key" --secureboot-certificate "$cert" \
    --output installer.efi
sbverify --cert "$cert" installer.efi
# The same entry, starting the UKI instead of a kernel and initramfs
{
    grep -E '^(title|sort-key)[[:space:]]' entry.conf
    echo "efi      /$boot/installer.efi"
} > uki-entry.conf
cat uki-entry.conf

# shim starts grubx64.efi next to it: systemd-boot under shim's fixed name. mmx64.efi is MokManager
sbsign --key "$key" --cert "$cert" --output grubx64.efi systemd-boot.efi
cp "$shim/shimx64.efi" BOOTx64.EFI
cp "$shim/mmx64.efi" mmx64.efi
openssl x509 -in "$cert" -outform DER -out installer.cer
openssl x509 -in "$system_cert" -outform DER -out MOK.cer

# The EFI partition has only a few MB free: remove the kernel and initramfs first (the UKI holds
# them), then add the UKI in their place
chmod u+w "$efi"
mdel -i "$efi" "::/$boot/vmlinuz-linux" "::/$boot/initramfs-linux.img" "::/$serial"
mcopy -i "$efi" installer.efi "::/$boot/"
mcopy -o -i "$efi" uki-entry.conf "::/$entry"
mcopy -o -i "$efi" BOOTx64.EFI grubx64.efi mmx64.efi ::/EFI/BOOT/
mcopy -o -i "$efi" installer.cer MOK.cer ::/

# -boot_image any replay keeps the ISO's boot setup, with the changed EFI partition in place.
# The kernel and initramfs go from the ISO 9660 side too (the UKI holds them, and nothing else uses
# them: the stick boots UEFI only)
xorriso -indev "$iso" -outdev "$iso.new" \
    -map BOOTx64.EFI /EFI/BOOT/BOOTx64.EFI \
    -map grubx64.efi /EFI/BOOT/grubx64.efi \
    -map mmx64.efi /EFI/BOOT/mmx64.efi \
    -map installer.efi "/$boot/installer.efi" \
    -map uki-entry.conf "/$entry" \
    -rm "/$serial" "/$boot/vmlinuz-linux" "/$boot/initramfs-linux.img" -- \
    -map installer.cer /installer.cer \
    -map MOK.cer /MOK.cer \
    -boot_image any replay \
    -append_partition 2 0xef "$efi"
mv "$iso.new" "$iso"

cd /
rm -rf "$work"
echo "Secure Boot: $iso starts shim, then systemd-boot and the installer's UKI, both signed with the installer key"

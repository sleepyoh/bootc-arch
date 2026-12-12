# Patches for bootc

bootc is built from its newest release tag in the Containerfile's `bootc-builder` stage. Every
`*.patch` here is applied to that source before building (`git apply`, in name order). If a new
release doesn't take a patch anymore, the build stops: check whether upstream fixed it, then delete
the patch or update it.

| Patch | Why | Upstream |
|---|---|---|
| `0001-composefs-status-Allow-mixed-boot-types-with-systemd.patch` | `bootc upgrade` from an install with Type1 boot entries to an image with a UKI fails with "Conflicting boot types" and leaves bootc unusable. Only GRUB needs a single boot type; with systemd-boot both kinds of entries work side by side. Needed to move installed machines to the signed UKI images | [bootc-dev/bootc#2556](https://github.com/bootc-dev/bootc/issues/2556), not sent yet |

Made in a fork of bootc (`git format-patch -1`). Tested 2026-12-12 in VMs on bootc 1.17.6: Type1 →
UKI upgrade with and without LUKS, /etc merge, rollback both ways, GC of the old Type1 deployment.
Then on two real laptops the same day, both with LUKS: a plain `bootc upgrade` from a Type1 build
with this fix to a signed UKI build, then `secureboot-enroll` and Secure Boot on.

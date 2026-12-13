# Patches for bootc

bootc is built from its newest release tag in the Containerfile's `bootc-builder` stage. Every
`*.patch` here is applied to that source before building (`git apply`, in name order). If a new
release doesn't take a patch anymore, the build stops: check whether upstream fixed it, then delete
the patch or update it.

There are no patches right now: bootc is built as released.

## Dropped

| Patch | Why it was here | Why it went |
|---|---|---|
| `0001-composefs-status-Allow-mixed-boot-types-with-systemd.patch` | `bootc upgrade` from an install with Type 1 boot entries (plain kernel and initramfs) to an image with a UKI fails with "Conflicting boot types" and leaves bootc stuck. It let installed machines move to the signed UKI images ([bootc-dev/bootc#2556](https://github.com/bootc-dev/bootc/issues/2556)) | Every image built with a MOK key has a UKI, so the patch was only needed once per install, for the move from Type 1. Dropped to build plain upstream bootc. The last state with it is the `bootc-patched` branch |

Without it, a machine must not switch between a Type 1 image and a UKI image: see the README's
[Secure Boot](../../README.md#secure-boot) section.

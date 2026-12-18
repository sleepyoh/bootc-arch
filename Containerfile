# Secure Boot: shim, the first-stage loader signed by Microsoft, which every PC with Secure Boot
# on accepts. Arch has none, so take Fedora's (newest release). It starts our systemd-boot, signed
# with our own key (the sign stage below), once that key is enrolled in shim's list (MOK).
FROM registry.fedoraproject.org/fedora:latest AS shim

RUN dnf -y install --setopt=install_weak_deps=False shim-x64 && \
    rpm -q shim-x64 && \
    mkdir /shim && cp /boot/efi/EFI/fedora/shimx64.efi /boot/efi/EFI/fedora/mmx64.efi /shim/

# Build context: makes the scripts, settings.env and system_files/ available to build.sh without
# copying them into the final image. Only the chosen flavor's folder is included, as /flavor.
FROM scratch AS ctx
ARG FLAVOR
COPY build.sh settings.env registries.sh /
COPY base /base
COPY flavors/${FLAVOR} /flavor
COPY apps /apps
COPY finish /finish
COPY system_files /system_files
COPY secureboot/MOK.crt secureboot/sign.sh /secureboot/
# The public key installed systems check updates against (registries.sh)
COPY cosign.pub /
COPY --from=shim /shim /shim

# bootc isn't in the Arch repos, so build it from upstream git (same as bootcrew).
# Built without the selinux feature: Arch doesn't use SELinux and has no libselinux package.
FROM quay.io/archlinux/archlinux:latest AS bootc-builder

RUN pacman -Syu --noconfirm make git rust go-md2man ostree glibc pkgconf

# Built on disk, not in a tmpfs /tmp: the build is several GB, more than half the build
# server's RAM (the linker died with a bus error). This stage is thrown away anyway.
# The newest release (vX.Y.Z tag), not main: released code, and the version it reports is exact.
RUN tag=$(git ls-remote --tags --refs --sort=-v:refname https://github.com/bootc-dev/bootc.git 'v*' | \
        grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+$' | head -1) && \
    echo "bootc $tag" && \
    git clone --depth 1 --branch "$tag" https://github.com/bootc-dev/bootc.git /build/bootc && \
    make -C /build/bootc bin install install-ostree-hooks DESTDIR=/output \
        CARGO_OPTIONS="--no-default-features --features install-to-disk"

FROM quay.io/archlinux/archlinux:latest AS system

COPY --from=bootc-builder /output /

# The flavor's name, for the scripts (the image's name in os-release)
ARG FLAVOR
# Every flavor's name, for the signature policy (registries.sh)
ARG FLAVORS

# Optional secret, never stored in the image: github_token (GitHub Actions, so the scripts' GitHub
# API calls don't hit the anonymous limit). Not the Secure Boot key: this step runs code from
# outside the Arch repos (the AUR, upstream releases), so only the sign stage below gets it.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=secret,id=github_token \
    /ctx/build.sh

# Signs systemd-boot with the Secure Boot key, the optional secret mok_key (secureboot/MOK.key;
# without it the image is unsigned). A throwaway stage that runs nothing else (secureboot/sign.sh):
# only the signed systemd-boot and the certificate go into the image.
FROM system AS sign
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=secret,id=mok_key \
    bash /ctx/secureboot/sign.sh /out

FROM system
COPY --from=sign /out/ /

LABEL containers.bootc=1

# Verify the final image is a valid bootc image
RUN bootc container lint

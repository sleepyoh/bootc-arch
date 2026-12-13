# Secure Boot: shim, the first-stage loader signed by Microsoft, which every PC with Secure Boot
# on accepts. Arch has none, so take Fedora's (newest release). It starts our systemd-boot, signed
# with our own key (finish/03secureboot.sh), once that key is enrolled in shim's list (MOK).
FROM registry.fedoraproject.org/fedora:latest AS shim

RUN dnf -y install --setopt=install_weak_deps=False shim-x64 && \
    rpm -q shim-x64 && \
    mkdir /shim && cp /boot/efi/EFI/fedora/shimx64.efi /boot/efi/EFI/fedora/mmx64.efi /shim/

# Build context: makes the scripts, settings.env and system_files/ available to build.sh without
# copying them into the final image. Only the chosen flavor's folder is included, as /flavor.
FROM scratch AS ctx
ARG FLAVOR
COPY build.sh settings.env /
COPY base /base
COPY flavors/${FLAVOR} /flavor
COPY apps /apps
COPY finish /finish
COPY system_files /system_files
COPY secureboot/MOK.crt /secureboot/
# The public key installed systems check updates against (base/04settings.sh)
COPY cosign.pub /
COPY --from=shim /shim /shim

# bootc isn't in the Arch repos, so build it from upstream git (same as bootcrew).
# Built without the selinux feature: Arch doesn't use SELinux and has no libselinux package.
FROM quay.io/archlinux/archlinux:latest AS bootc-builder

RUN pacman -Syu --noconfirm make git rust go-md2man ostree glibc pkgconf

# Our fixes on top of the release, until upstream has them (patches/bootc/README.md; none right
# now). If a new release no longer takes a patch, the build stops here: check whether upstream has
# fixed it.
COPY patches/bootc /patches

# Built on disk, not in a tmpfs /tmp: the build is several GB, more than half the build
# server's RAM (the linker died with a bus error). This stage is thrown away anyway.
# The newest release (vX.Y.Z tag), not main: released code, and the version it reports is exact.
RUN tag=$(git ls-remote --tags --refs --sort=-v:refname https://github.com/bootc-dev/bootc.git 'v*' | \
        grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+$' | head -1) && \
    echo "bootc $tag" && \
    git clone --depth 1 --branch "$tag" https://github.com/bootc-dev/bootc.git /build/bootc && \
    for patch in /patches/*.patch; do \
        [ -e "$patch" ] || continue; \
        echo "Applying $patch" && git -C /build/bootc apply "$patch" || exit 1; \
    done && \
    make -C /build/bootc bin install install-ostree-hooks DESTDIR=/output \
        CARGO_OPTIONS="--no-default-features --features install-to-disk"

FROM quay.io/archlinux/archlinux:latest

COPY --from=bootc-builder /output /

# The flavor's name, for the scripts (the image's name in os-release)
ARG FLAVOR
# Every flavor's name, for the signature policy (base/04settings.sh)
ARG FLAVORS

# github_token is optional: the GitHub Actions build passes its token so the GitHub API calls in
# the scripts don't hit the limit for anonymous requests. mok_key, the Secure Boot signing key
# (secureboot/MOK.key), is optional too: without it the image is unsigned. A secret never ends
# up in the image.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=secret,id=github_token \
    --mount=type=secret,id=mok_key \
    /ctx/build.sh

LABEL containers.bootc 1

# Verify the final image is a valid bootc image
RUN bootc container lint

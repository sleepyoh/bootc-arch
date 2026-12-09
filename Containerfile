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

FROM quay.io/archlinux/archlinux:latest

COPY --from=bootc-builder /output /

# The flavor's name, for the scripts (the image's name in os-release)
ARG FLAVOR

# github_token is optional: the GitHub Actions build passes its token so the GitHub API calls in
# the scripts don't hit the limit for anonymous requests. A secret never ends up in the image.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=secret,id=github_token \
    /ctx/build.sh

LABEL containers.bootc 1

# Verify the final image is a valid bootc image
RUN bootc container lint

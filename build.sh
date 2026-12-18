#!/bin/bash
set -euxo pipefail

# Runs inside the image build. /ctx is the repo, with the chosen flavor's folder as /ctx/flavor
# (see the Containerfile).

: "${FLAVOR:?No flavor given: build with just build <flavor>, or podman build --build-arg FLAVOR=<flavor>}"

# Load settings.env, exported so every script below can use the settings
set -a
# shellcheck source=settings.env
source /ctx/settings.env
set +a

# Header file for curl calls to the GitHub API (curl -H "@$GITHUB_AUTH"): the token if the build
# got one (GitHub Actions), otherwise empty, for anonymous requests. Written without the token
# in the command line, so set -x doesn't print it. /tmp is a tmpfs and never reaches the image.
# Readable by root only: apps/makepkg.sh builds as another user, in /tmp too.
export GITHUB_AUTH=/tmp/github-auth.header
(
    umask 077
    if [[ -r /run/secrets/github_token ]]; then
        { printf 'Authorization: Bearer '; cat /run/secrets/github_token; echo; } > "$GITHUB_AUTH"
    else
        : > "$GITHUB_AUTH"
    fi
)

# Copy system_files/ from the repo into the image root
cp -avf /ctx/system_files/. /

# Run the scripts in this order, by number within each folder. The flavor's
# 02apps.sh picks which apps it wants from apps/.
for script in \
    /ctx/base/*.sh \
    /ctx/flavor/*.sh \
    /ctx/finish/*.sh
do
    echo "=== Running ${script#/ctx/}"
    bash "$script"
done

echo "Build process completed."

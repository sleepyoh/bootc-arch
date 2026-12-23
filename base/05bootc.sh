#!/bin/bash
set -euxo pipefail

# bootc only updates to our signed images, while podman, toolbox and distrobox can still pull
# anything. They all read the same policy.json, and bootc has no setting for another one, so
# /usr/bin/bootc becomes a small wrapper that points the real bootc at a stricter policy of its own.

# The rules from cosign-policy.sh (04settings.sh), but everything else is refused. Except local
# podman storage: installing copies the image from there, after podman checked its signature
jq '.default = [{type: "reject"}]
    | .transports = {
        docker: .transports.docker,
        "containers-storage": {"": [{type: "insecureAcceptAnything"}]}
    }' /usr/share/containers/policy.json > /usr/share/containers/bootc-policy.json

mv /usr/bin/bootc /usr/libexec/bootc
install -m755 /dev/stdin /usr/bin/bootc <<'EOF'
#!/bin/bash
# Runs bootc with its own signature policy: only our signed images (docs/security.md).
# exec -a: bootc is also started through links and looks at the name it was called by
export CONTAINERS_POLICY_JSON="${CONTAINERS_POLICY_JSON:-/usr/share/containers/bootc-policy.json}"
exec -a "$0" /usr/libexec/bootc "$@"
EOF

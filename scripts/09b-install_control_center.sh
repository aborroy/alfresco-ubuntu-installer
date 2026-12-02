#!/bin/bash
# =============================================================================
# Alfresco Control Center Installation Script
# =============================================================================
# Installs Alfresco Control Center, the administration UI, as static files
# served by Nginx at /admin/.
#
# Control Center is only published as a container image on quay.io
# (quay.io/alfresco/alfresco-control-center). This script downloads the image
# layers with curl from the registry, without Docker, and extracts the static
# application (/usr/share/nginx/html) and its app.config.json template.
#
# This script:
# - Skips everything when CONTROL_CENTER_VERSION is not set in the profile
# - Downloads the image for the host architecture (amd64 or arm64)
# - Installs the application to /var/www/alfresco-control-center
# - Writes app.config.json for the repository (ECM provider, basic auth)
#
# Prerequisites:
# - Run 00-generate-config.sh first to create configuration
# - Internet connectivity to quay.io
# - python3 (installed by default on Ubuntu)
# - sudo privileges
#
# Usage:
#   bash scripts/09b-install_control_center.sh
# =============================================================================

# Load common functions and configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

# -----------------------------------------------------------------------------
# Configuration
# -----------------------------------------------------------------------------
CC_REGISTRY="quay.io"
CC_REPOSITORY="alfresco/alfresco-control-center"
CC_WEB_ROOT="/var/www/alfresco-control-center"
ACCEPT_INDEX="application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json"
ACCEPT_MANIFEST="application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json"

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------
main() {
    log_step "Starting Alfresco Control Center installation..."

    load_config

    if [ -z "${CONTROL_CENTER_VERSION:-}" ]; then
        log_info "CONTROL_CENTER_VERSION is not set in this profile; skipping Control Center"
        exit 0
    fi

    check_prerequisites curl tar python3

    # Skip if this version is already installed
    if [ -f "${CC_WEB_ROOT}/.version" ] && [ "$(cat "${CC_WEB_ROOT}/.version")" = "$CONTROL_CENTER_VERSION" ]; then
        log_info "Control Center ${CONTROL_CENTER_VERSION} is already installed in ${CC_WEB_ROOT}"
        exit 0
    fi

    local work_dir
    work_dir=$(mktemp -d)
    # shellcheck disable=SC2064
    trap "rm -rf '$work_dir'" EXIT

    download_image "$work_dir/rootfs"
    install_files "$work_dir/rootfs"
    write_app_config

    log_info "Control Center ${CONTROL_CENTER_VERSION} installed in ${CC_WEB_ROOT}"
    log_info "It is served at /admin/ after running 10-install_nginx.sh"
}

# -----------------------------------------------------------------------------
# Host architecture as used in image indexes
# -----------------------------------------------------------------------------
image_arch() {
    case "$(uname -m)" in
        x86_64)        echo "amd64" ;;
        aarch64|arm64) echo "arm64" ;;
        *)
            log_error "Unsupported architecture: $(uname -m)"
            exit 1
            ;;
    esac
}

# -----------------------------------------------------------------------------
# Download the image layers and extract the files Control Center needs
# -----------------------------------------------------------------------------
download_image() {
    local rootfs=$1
    local arch token index digest manifest layers layer
    arch=$(image_arch)
    mkdir -p "$rootfs"

    log_step "Downloading ${CC_REGISTRY}/${CC_REPOSITORY}:${CONTROL_CENTER_VERSION} (${arch})..."

    token=$(curl -fsSL "https://${CC_REGISTRY}/v2/auth?service=${CC_REGISTRY}&scope=repository:${CC_REPOSITORY}:pull" \
        | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])') || {
        log_error "Could not get a registry token from ${CC_REGISTRY}"
        exit 1
    }

    index=$(curl -fsSL -H "Authorization: Bearer ${token}" -H "Accept: ${ACCEPT_INDEX}" \
        "https://${CC_REGISTRY}/v2/${CC_REPOSITORY}/manifests/${CONTROL_CENTER_VERSION}") || {
        log_error "Control Center tag ${CONTROL_CENTER_VERSION} not found on ${CC_REGISTRY}"
        exit 1
    }

    digest=$(echo "$index" | python3 -c '
import json, sys
arch = sys.argv[1]
for m in json.load(sys.stdin).get("manifests", []):
    p = m.get("platform", {})
    if p.get("os") == "linux" and p.get("architecture") == arch:
        print(m["digest"])
        break
' "$arch")
    if [ -z "$digest" ]; then
        log_error "No ${arch} image found for Control Center ${CONTROL_CENTER_VERSION}"
        exit 1
    fi

    manifest=$(curl -fsSL -H "Authorization: Bearer ${token}" -H "Accept: ${ACCEPT_MANIFEST}" \
        "https://${CC_REGISTRY}/v2/${CC_REPOSITORY}/manifests/${digest}")
    layers=$(echo "$manifest" | python3 -c 'import json,sys; print("\n".join(l["digest"] for l in json.load(sys.stdin)["layers"]))')

    # Layers are applied in order; only the application files are extracted.
    for layer in $layers; do
        curl -fsSL -H "Authorization: Bearer ${token}" \
            "https://${CC_REGISTRY}/v2/${CC_REPOSITORY}/blobs/${layer}" \
            | tar -xzf - -C "$rootfs" --wildcards --no-same-owner \
                'usr/share/nginx/html*' 'etc/nginx/templates/app.config.json.template' 2>/dev/null || true
    done

    if [ ! -f "${rootfs}/usr/share/nginx/html/index.html" ]; then
        log_error "Control Center files not found in the downloaded image"
        exit 1
    fi
    log_info "Image downloaded and extracted"
}

# -----------------------------------------------------------------------------
# Install the static application
# -----------------------------------------------------------------------------
install_files() {
    local rootfs=$1

    log_step "Installing Control Center files..."
    sudo rm -rf "$CC_WEB_ROOT"
    sudo mkdir -p "$CC_WEB_ROOT"
    sudo cp -r "${rootfs}/usr/share/nginx/html/." "$CC_WEB_ROOT/"
    if [ -f "${rootfs}/etc/nginx/templates/app.config.json.template" ]; then
        sudo cp "${rootfs}/etc/nginx/templates/app.config.json.template" "${CC_WEB_ROOT}/app.config.json"
    fi
    echo "$CONTROL_CENTER_VERSION" | sudo tee "${CC_WEB_ROOT}/.version" > /dev/null
}

# -----------------------------------------------------------------------------
# app.config.json: the same changes the image entrypoint applies for
# APP_CONFIG_PROVIDER=ECM and APP_CONFIG_AUTH_TYPE=BASIC
# -----------------------------------------------------------------------------
write_app_config() {
    local config="${CC_WEB_ROOT}/app.config.json"

    if [ ! -f "$config" ]; then
        log_error "app.config.json not found in ${CC_WEB_ROOT}"
        exit 1
    fi
    sudo sed -i \
        -e 's/"providers": "[^"]*"/"providers": "ECM"/' \
        -e 's/"authType": "[^"]*"/"authType": "BASIC"/' \
        "$config"
    sudo chown -R www-data:www-data "$CC_WEB_ROOT" 2>/dev/null || true
    log_info "app.config.json configured (providers ECM, authType BASIC)"
}

main "$@"

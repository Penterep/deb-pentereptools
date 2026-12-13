#!/bin/sh
set -eu

DEB_URL="https://raw.githubusercontent.com/Penterep/deb-pentereptools/main/packages/penterep-tools-0.3.deb"
RPM_URL="https://raw.githubusercontent.com/Penterep/deb-pentereptools/main/packages/penterep-tools-0.3.rpm"

# Keep the entry point last so a piped shell reads the implementation before
# starting a package manager. Both package formats need root and network access.
main() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "Run this installer with sudo." >&2
        exit 1
    fi

    ID=
    ID_LIKE=
    PRETTY_NAME=
    if [ -r /etc/os-release ]; then
        . /etc/os-release
    elif [ -r /usr/lib/os-release ]; then
        . /usr/lib/os-release
    else
        echo "Cannot identify this system: os-release is missing." >&2
        exit 1
    fi

    # Prefer ID; use the ordered ID_LIKE list for derivative distributions.
    # Do not choose based only on commands: multiple package managers may exist.
    PACKAGE_MANAGER=
    set -f
    for distribution in "$ID" $ID_LIKE; do
        case "$distribution" in
            debian|ubuntu)
                PACKAGE_MANAGER=apt-get
                PACKAGE_URL=$DEB_URL
                PACKAGE_SUFFIX=deb
                break
                ;;
            fedora|rhel|centos|rocky|almalinux|ol)
                PACKAGE_MANAGER=dnf
                PACKAGE_URL=$RPM_URL
                PACKAGE_SUFFIX=rpm
                break
                ;;
            suse|opensuse|opensuse-*|sles|sled)
                PACKAGE_MANAGER=zypper
                PACKAGE_URL=$RPM_URL
                PACKAGE_SUFFIX=rpm
                break
                ;;
        esac
    done

    if [ -z "$PACKAGE_MANAGER" ]; then
        echo "Unsupported system: ${PRETTY_NAME:-${ID:-unknown}}. Expected a Debian, Fedora/RHEL or openSUSE/SUSE family system." >&2
        exit 1
    fi
    for required in "$PACKAGE_MANAGER" curl mktemp chmod rm; do
        if ! command -v "$required" >/dev/null 2>&1; then
            echo "Required command is missing: $required" >&2
            exit 1
        fi
    done

    PACKAGE_FILE=$(mktemp "/tmp/penterep-tools.XXXXXX.$PACKAGE_SUFFIX")
    trap 'rm -f "$PACKAGE_FILE"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    echo "[+] Detected ${PRETTY_NAME:-$ID}; installing via $PACKAGE_MANAGER."
    echo "[+] Downloading Penterep Tools..."
    curl -fsSL "$PACKAGE_URL" -o "$PACKAGE_FILE"

    # Keep the temporary archive readable by apt's sandboxed _apt account.
    chmod 644 "$PACKAGE_FILE"

    echo "[+] Installing Penterep Tools..."
    case "$PACKAGE_MANAGER" in
        apt-get)
            DEBIAN_FRONTEND=noninteractive apt-get install -y "$PACKAGE_FILE" </dev/null
            ;;
        dnf)
            dnf install -y "$PACKAGE_FILE" </dev/null
            ;;
        zypper)
            # Published RPMs are currently unsigned. Allow only the local RPM;
            # repository package signature checks remain enabled.
            zypper --non-interactive install --allow-unsigned-rpm "$PACKAGE_FILE" </dev/null
            ;;
    esac
}

main "$@"

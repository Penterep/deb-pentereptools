#!/bin/sh
set -eu

if [ "$#" -gt 1 ]; then
    echo "Usage: $0 [output-directory]" >&2
    exit 1
fi

command -v dpkg-deb >/dev/null 2>&1 || {
    echo "dpkg-deb is required; install the dpkg package." >&2
    exit 1
}

PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PACKAGE_ROOT="$PROJECT_DIR/build/package-root"
VERSION=$(sed -n 's/^Version: //p' "$PACKAGE_ROOT/DEBIAN/control")

# Keep the version safe for use in a filename; dpkg-deb validates metadata.
case "$VERSION" in
    ''|*[!A-Za-z0-9.+:~_-]*) echo "Unsupported DEB version: $VERSION" >&2; exit 1 ;;
esac

OUTPUT_DIR=${1:-"$PROJECT_DIR/build/output"}
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR=$(CDPATH= cd -- "$OUTPUT_DIR" && pwd)
BUILD_DIR=$(mktemp -d "$OUTPUT_DIR/.penterep-deb.XXXXXX")
cleanup() {
    rm -rf "$BUILD_DIR"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Normalize archive ownership without sudo. Preserve source permissions and
# replace the output only after dpkg-deb successfully completes the build.
PACKAGE_FILE="penterep-tools-$VERSION.deb"
dpkg-deb --build --root-owner-group "$PACKAGE_ROOT" "$BUILD_DIR/$PACKAGE_FILE"
mv "$BUILD_DIR/$PACKAGE_FILE" "$OUTPUT_DIR/$PACKAGE_FILE"
printf 'Built DEB in %s\n' "$OUTPUT_DIR/$PACKAGE_FILE"

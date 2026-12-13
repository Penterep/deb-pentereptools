#!/bin/sh
set -eu

if [ "$#" -gt 1 ]; then
    echo "Usage: $0 [output-directory]" >&2
    exit 1
fi

command -v rpmbuild >/dev/null 2>&1 || {
    echo "rpmbuild is required; install the rpm-build package." >&2
    exit 1
}

PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VERSION=$(sed -n 's/^Version: //p' "$PROJECT_DIR/build/package-root/DEBIAN/control")
RELEASE=${RPM_RELEASE:-2}

# Limit substitutions to RPM version/release characters. Debian epochs or
# revisions need an explicit versioning decision instead of a silent rewrite.
case "$VERSION" in
    ''|*[!A-Za-z0-9._+]*) echo "Unsupported RPM version: $VERSION" >&2; exit 1 ;;
esac
case "$RELEASE" in
    ''|*[!0-9]*|0) echo "RPM_RELEASE must be a positive integer." >&2; exit 1 ;;
esac

OUTPUT_DIR=${1:-"$PROJECT_DIR/build/output"}
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR=$(CDPATH= cd -- "$OUTPUT_DIR" && pwd)
BUILD_DIR=$(mktemp -d "${TMPDIR:-/tmp}/penterep-rpmbuild.XXXXXX")
cleanup() {
    rm -rf "$BUILD_DIR"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for directory in BUILD BUILDROOT RPMS SOURCES SPECS SRPMS source; do
    mkdir -p "$BUILD_DIR/$directory"
done

SOURCE_DIR="$BUILD_DIR/source/penterep-tools-$VERSION"
mkdir -p "$SOURCE_DIR"
cp -a "$PROJECT_DIR/build/package-root" "$SOURCE_DIR/"
cp "$PROJECT_DIR/README.md" "$PROJECT_DIR/CHANGELOG.md" "$PROJECT_DIR/LICENSE" "$SOURCE_DIR/"
cp -a "$PROJECT_DIR/docs" "$SOURCE_DIR/"
tar --sort=name --owner=0 --group=0 --numeric-owner \
    -czf "$BUILD_DIR/SOURCES/penterep-tools-$VERSION.tar.gz" \
    -C "$BUILD_DIR/source" "penterep-tools-$VERSION"

# Reuse the current DEB lifecycle implementation without changing DEB files.
cp "$PROJECT_DIR/build/package-root/DEBIAN/postinst" "$BUILD_DIR/SOURCES/package-postinst.sh"
cat "$PROJECT_DIR/build/rpm/postun-prefix.sh" \
    "$PROJECT_DIR/build/package-root/DEBIAN/postrm" > "$BUILD_DIR/SOURCES/package-postun.sh"
sed -e "s/@VERSION@/$VERSION/g" -e "s/@RELEASE@/$RELEASE/g" \
    "$PROJECT_DIR/build/rpm/penterep-tools.spec.in" > "$BUILD_DIR/SPECS/penterep-tools.spec"

rpmbuild -ba --define "_topdir $BUILD_DIR" --define '_rpmformat 4' \
    "$BUILD_DIR/SPECS/penterep-tools.spec"

cp "$BUILD_DIR/RPMS/noarch/penterep-tools-$VERSION-$RELEASE.noarch.rpm" "$OUTPUT_DIR/"
cp "$BUILD_DIR/SRPMS/penterep-tools-$VERSION-$RELEASE.src.rpm" "$OUTPUT_DIR/"
printf 'Built RPM and source RPM in %s\n' "$OUTPUT_DIR"

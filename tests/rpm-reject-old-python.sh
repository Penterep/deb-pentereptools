#!/bin/bash
set -euo pipefail

if [ "$EUID" -ne 0 ] || { [ ! -f /run/.containerenv ] && [ ! -f /.dockerenv ]; }; then
    echo "Run this test as root inside a disposable container." >&2
    exit 1
fi
if [ "$#" -ne 1 ]; then
    echo "Usage: $0 package.rpm" >&2
    exit 1
fi
/usr/bin/python3 -c 'import sys; assert sys.version_info < (3, 10)'
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT
rpm -qa | sort > "$TEST_DIR/before"
if dnf install -y "$(realpath "$1")" > "$TEST_DIR/install.log" 2>&1; then
    echo "An unsupported default Python should reject installation." >&2
    exit 1
fi
grep -F '(python(abi) >= 3.10 with /usr/bin/python3)' "$TEST_DIR/install.log"
rpm -qa | sort > "$TEST_DIR/after"
test "$(cat "$TEST_DIR/before")" = "$(cat "$TEST_DIR/after")"
if rpm -q penterep-tools >/dev/null 2>&1; then
    echo "Package should not be installed." >&2
    exit 1
fi
test ! -e /opt/penterep-tools
printf 'PASS: unsupported default Python rejected without package changes\n'

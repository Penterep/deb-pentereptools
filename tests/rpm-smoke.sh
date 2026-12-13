#!/bin/bash
set -euo pipefail

# Run only in a disposable container. This test installs and removes a package.
if [ "$EUID" -ne 0 ] || { [ ! -f /run/.containerenv ] && [ ! -f /.dockerenv ]; }; then
    echo "Run this test as root inside a disposable container." >&2
    exit 1
fi
if [ "$#" -ne 2 ]; then
    echo "Usage: $0 first.rpm newer-release.rpm" >&2
    exit 1
fi

FIRST_RPM=$(realpath "$1")
UPGRADE_RPM=$(realpath "$2")
VENV=/opt/penterep-tools/penterep-tools
REGISTER=/usr/lib/penterep-tools/register-tools
DESKTOP=/usr/share/applications/penterep-ptrpmsmoke.desktop

if command -v dnf >/dev/null 2>&1; then
    dnf install -y "$FIRST_RPM"
elif command -v zypper >/dev/null 2>&1; then
    # Locally built test artifacts are unsigned.
    zypper --non-interactive --no-gpg-checks install "$FIRST_RPM"
else
    echo "This test needs dnf or zypper to resolve dependencies." >&2
    exit 1
fi

# A fresh environment must use the distribution default, not a parallel Python.
test "$(head -n 1 /usr/lib/penterep-tools/ptvenv)" = '#!/usr/bin/python3'
SYSTEM_PYTHON=$(/usr/bin/python3 -c 'import os,sys; print(os.path.realpath(sys.executable))')
VENV_PYTHON=$("$VENV/bin/python" -c 'import os,sys; print(os.path.realpath(sys._base_executable))')
test "$VENV_PYTHON" = "$SYSTEM_PYTHON"
rpm -q --requires penterep-tools | grep -Fx /usr/bin/python3
if rpm -q --requires penterep-tools | grep -Eq '^/usr/bin/python3\.[0-9]'; then
    echo "Unexpected version-specific Python dependency" >&2
    exit 1
fi
/usr/bin/python3 --version

# A successful package-manager exit alone does not prove that RPM post ran OK.
test -x /usr/bin/ptmanager
/usr/bin/ptmanager --help >/dev/null
"$VENV/bin/python" -m pip check
test -f /usr/share/applications/penterep-ptmanager.desktop
printf 'keep runtime\n' > "$VENV/preserved-by-upgrade"
mkdir -p /root/.penterep/rpm-smoke /home/rpm-smoke/.penterep/rpm-smoke
printf 'keep home\n' > /root/.penterep/rpm-smoke/config
printf 'keep home\n' > /home/rpm-smoke/.penterep/rpm-smoke/config

# A harmless local fixture exercises registration without invoking a tool scan.
printf '#!/bin/sh\nprintf "smoke tool\\n"\n' > "$VENV/bin/ptrpmsmoke"
chmod 755 "$VENV/bin/ptrpmsmoke"
"$REGISTER" ptrpmsmoke
test "$(/usr/bin/ptrpmsmoke)" = 'smoke tool'
test -f "$DESKTOP"

# An evidence record alone must never authorize removal of somebody else's file.
printf 'unmanaged\n' > /usr/bin/ptrpmunmanaged
printf 'unmanaged\n' > /usr/share/applications/penterep-ptrpmunmanaged.desktop
touch /opt/penterep-tools/scripts/ptrpmunmanaged

rpm -Uvh "$UPGRADE_RPM"
grep -Fxq 'keep runtime' "$VENV/preserved-by-upgrade"
test "$(/usr/bin/ptrpmsmoke)" = 'smoke tool'
test -f "$DESKTOP"

rpm -Uvh --replacepkgs "$UPGRADE_RPM"
grep -Fxq 'keep runtime' "$VENV/preserved-by-upgrade"
test "$(/usr/bin/ptrpmsmoke)" = 'smoke tool'
"$VENV/bin/python" -m pip check

"$REGISTER" --remove ptrpmsmoke
test ! -e /usr/bin/ptrpmsmoke
test ! -e "$DESKTOP"
test ! -e /opt/penterep-tools/scripts/ptrpmsmoke
test -x "$VENV/bin/ptrpmsmoke"
"$REGISTER" ptrpmsmoke

rpm -e penterep-tools
test ! -e /opt/penterep-tools
test ! -e /usr/bin/ptmanager
test ! -e /usr/bin/ptrpmsmoke
test ! -e "$DESKTOP"
test ! -e /usr/share/applications/penterep-ptmanager.desktop
grep -Fxq 'unmanaged' /usr/bin/ptrpmunmanaged
grep -Fxq 'unmanaged' /usr/share/applications/penterep-ptrpmunmanaged.desktop
grep -Fxq 'keep home' /root/.penterep/rpm-smoke/config
grep -Fxq 'keep home' /home/rpm-smoke/.penterep/rpm-smoke/config
printf 'PASS: install, upgrade, reinstall, registration, erase and preserved home files\n'

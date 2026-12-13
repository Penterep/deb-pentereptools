#!/bin/bash
# RPM passes the number of remaining package instances. Only the final erase
# may delete runtime state; an old version's postun also runs during upgrades.
if [ "${1:-}" != "0" ]; then
    exit 0
fi

# The build appends the shared DEBIAN/postrm, which expects a named action.
set -- remove

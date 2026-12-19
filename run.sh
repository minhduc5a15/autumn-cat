#!/bin/sh
set -eu
cd "$(dirname "$0")"
engine=${GODOT_BIN:-$(command -v godot4 || command -v godot || true)}
if [ -z "$engine" ]; then
    echo 'Set GODOT_BIN to a Godot 4.4+ executable.' >&2
    exit 1
fi
if [ -n "${DISPLAY:-}" ]; then
    exec "$engine" --path . --display-driver x11 "$@"
fi
exec "$engine" --path . --display-driver wayland "$@"

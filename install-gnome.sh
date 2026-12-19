#!/bin/sh
set -eu
cd "$(dirname "$0")"
uuid=autumn-cat@minhduc5a15
dir="${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$uuid"
case "$(gnome-shell --version)" in
    *' 46.'*|*' 46') ;;
    *) echo "This extension targets GNOME Shell 46 on Ubuntu 24.04." >&2; exit 1 ;;
esac
mkdir -p "$dir"
install -m 644 gnome/metadata.json gnome/extension.js "$dir/"
echo "Log out and back in, then run: gnome-extensions enable $uuid"

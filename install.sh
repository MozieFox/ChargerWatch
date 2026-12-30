#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/charger-watch"
SYSTEMD_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

mkdir -p "$BIN_DIR" "$CONFIG_DIR" "$SYSTEMD_DIR"

install -m 0755 "$SCRIPT_DIR/bin/charger-watch.sh" "$BIN_DIR/charger-watch.sh"
install -m 0644 "$SCRIPT_DIR/systemd/charger-watch.service" "$SYSTEMD_DIR/charger-watch.service"

if [ ! -f "$CONFIG_DIR/config" ]; then
    cp "$SCRIPT_DIR/config/charger-watch.conf.example" "$CONFIG_DIR/config"
fi

systemctl --user daemon-reload
systemctl --user enable --now charger-watch.service
systemctl --user restart charger-watch.service

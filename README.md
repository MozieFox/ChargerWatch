# charger-watch

A lightweight Linux user daemon that monitors USB-C `ucsi_acpi` power-supply ports and sends a desktop notification when an undersized charger is connected to supported Dell laptops.

## How It Functions

1. **Model detection:** At startup, the script reads `/sys/devices/virtual/dmi/id/sys_vendor` and `/sys/devices/virtual/dmi/id/product_name` to identify the laptop (unless overridden via `MODEL_NAME_OVERRIDE`).
2. **Wattage lookup:** Matches the detected model against known 130W USB-C Dell workstations/XPS laptops, with optional overrides in `~/.config/charger-watch/config`.
3. **Per-port polling:** Checks every `/sys/class/power_supply/ucsi-source-psy-*` port every `POLL_INTERVAL` seconds (default: `3`). It tracks state per port so moving a charger between USB-C ports or docks doesn't mask a downgrade.
4. **Wattage calculation & debounce:** Reads `power_now` if available; otherwise computes rounded wattage from `voltage_max` and `current_max`. If an active port negotiates below `MIN_WATTS`, it waits `DEBOUNCE_SECONDS` (default: `2`) and re-checks to avoid false alarms during USB-PD handshake.
5. **Desktop alert:** Sends a critical notification via `notify-send` (`--app-name="Charger Watch"`, `-i ac-adapter-symbolic`) with the title **Undersized adapter** and message:

> Your <model> requires a <watts>W adapter. Performance may throttle.

## Requirements

- **OS / Init:** Linux with `systemd` user sessions (`systemd --user`)
- **Kernel driver:** `ucsi_acpi` exposing `/sys/class/power_supply/ucsi-source-psy-*`
- **Shell:** Bash 4.0 or newer (uses associative arrays)
- **Notifications:** `notify-send` (from `libnotify` / `libnotify-bin`) and a running desktop notification daemon (GNOME, KDE Plasma, XFCE, `dunst`, `mako`, `swaync`, etc.)
- **Icons:** A freedesktop-compatible icon theme providing `ac-adapter-symbolic` (optional; falls back per your theme)

## Supported Models

Designed for USB-C-only Dell laptops that use Dell's proprietary 130W USB-C negotiation (20V @ 6.5A) and throttle under standard 60W-100W USB-PD chargers:

| Series | Models | Default Threshold |
| :--- | :--- | :--- |
| **Dell Precision 17** | 5750, 5760, 5770 | 130W |
| **Dell XPS 17** | 9700, 9710, 9720, 9730 | 130W |
| **Dell Precision 15** | 5550, 5560, 5570 | 130W |
| **Dell XPS 15** | 9500, 9510, 9520, 9530 | 130W |

### Compatibility Notes

- **90W base SKUs:** Entry-level integrated-graphics configurations of some models shipped with a 90W adapter. Set `MIN_WATTS_OVERRIDE=90` in `~/.config/charger-watch/config` to avoid false alerts on 100W chargers.
- **Barrel-jack / non-`ucsi` laptops:** Not supported out of the box if they do not expose `/sys/class/power_supply/ucsi-source-psy-*`.
- **Kernel / PDO quirks:** Certain BIOS or kernel versions may report Dell's 130W charger as 100W (`5000000` uA instead of `6500000` uA). Verify your stock charger with the preflight command below.

## Setup Instructions

### Option 1: Automated Install (Recommended)

```bash
git clone https://github.com/moziefox/chargerwatch.git
cd chargerwatch
chmod +x install.sh
./install.sh
```

This copies the script to `~/.local/bin/charger-watch.sh`, installs the unit file to `~/.config/systemd/user/charger-watch.service`, creates `~/.config/charger-watch/config` if it doesn't exist, and enables/starts the user service.

### Option 2: Manual Setup

1. Create the target directories and copy the files:

```bash
mkdir -p ~/.local/bin ~/.config/charger-watch ~/.config/systemd/user
install -m 0755 bin/charger-watch.sh ~/.local/bin/charger-watch.sh
install -m 0644 systemd/charger-watch.service ~/.config/systemd/user/charger-watch.service
cp -n config/charger-watch.conf.example ~/.config/charger-watch/config
```

2. Reload `systemd` and enable the service on login:

```bash
systemctl --user daemon-reload
systemctl --user enable --now charger-watch.service
```

### Uninstall

```bash
systemctl --user disable --now charger-watch.service
rm -f ~/.config/systemd/user/charger-watch.service ~/.local/bin/charger-watch.sh
rm -rf ~/.config/charger-watch
systemctl --user daemon-reload
```

## Configuration

Edit `~/.config/charger-watch/config`:

```ini
# MODEL_NAME_OVERRIDE="Dell Precision 5770"
MIN_WATTS_OVERRIDE=130
POLL_INTERVAL=3
DEBOUNCE_SECONDS<2
```

Apply changes by restarting the user service:

```bash
systemctl --user restart charger-watch.service
```

## Verification & Troubleshooting

```bash
# Check service status and logs
systemctl --user status charger-watch.service --no-pager
journalctl --user -u charger-watch.service -n 30 --no-pager

# Check raw USB-C power-supply values with your stock charger plugged in
grep . /sys/class/power_supply/ucsi-source-psy-*/{online,voltage_max,current_max} 2>/dev/null

# Test notification rendering
notify-send --app-name="Charger Watch" -u critical -i ac-adapter-symbolic "Undersized adapter" "Testing notification appearance."
```

## License

MIT

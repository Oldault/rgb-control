#!/bin/bash
set -e

echo "=================================="
echo "  RGB Control - Installation"
echo "=================================="
echo

# Check for root
if [ "$EUID" -ne 0 ]; then
    echo "Please run as root: sudo ./install.sh"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="/usr/local/bin"

echo "[1/6] Installing system dependencies..."
pacman -S --noconfirm --needed liquidctl python i2c-tools

echo
echo "[2/6] Loading i2c modules..."
modprobe i2c-dev 2>/dev/null || true
modprobe i2c-piix4 2>/dev/null || true  # AMD
modprobe i2c-i801 2>/dev/null || true   # Intel

# Make modules load on boot
echo "i2c-dev" > /etc/modules-load.d/rgb-control.conf
# Detect CPU vendor and add appropriate module
if grep -q "AMD" /proc/cpuinfo; then
    echo "i2c-piix4" >> /etc/modules-load.d/rgb-control.conf
else
    echo "i2c-i801" >> /etc/modules-load.d/rgb-control.conf
fi

echo
echo "[3/6] Installing udev rules..."
cp "$SCRIPT_DIR/99-rgb-control.rules" /etc/udev/rules.d/
udevadm control --reload-rules
udevadm trigger

echo
echo "[4/6] Installing rgb command..."
cp "$SCRIPT_DIR/rgb" "$INSTALL_DIR/rgb"
chmod +x "$INSTALL_DIR/rgb"

echo
echo "[5/6] Installing systemd service..."
cp "$SCRIPT_DIR/rgb-daemon.service" /etc/systemd/system/
systemctl daemon-reload

echo
echo "[6/6] Initializing devices..."
# Run as the original user if available
if [ -n "$SUDO_USER" ]; then
    sudo -u "$SUDO_USER" liquidctl initialize --pump-mode balanced 2>/dev/null || true
else
    liquidctl initialize --pump-mode balanced 2>/dev/null || true
fi

echo
echo "=================================="
echo "  Installation Complete!"
echo "=================================="
echo
echo "Usage:"
echo "  rgb red              # All RGB red"
echo "  rgb blue --fans 50   # Blue + 50% fans"
echo "  rgb off              # Turn off RGB"
echo "  rgb status           # Show temps & fans"
echo "  rgb fans auto        # Auto fan speed"
echo "  rgb devices          # List devices"
echo
echo "Auto fan control daemon:"
echo "  sudo systemctl enable --now rgb-daemon"
echo
echo "You may need to log out and back in for"
echo "udev rules to take effect (or reboot)."
echo

#!/bin/bash
# Complete installation script for OTG Mode Detection
# Run this on the Pwnagotchi after transferring files

set -e

echo "=========================================="
echo "Installing OTG Mode Detection"
echo "=========================================="
echo ""

# Step 1: Create log directory
echo "Step 1: Creating log directory..."
sudo mkdir -p /var/log/pwnagotchi
sudo chmod 755 /var/log/pwnagotchi
echo "✓ Log directory created"

# Step 2: Install detection script
echo ""
echo "Step 2: Installing GPIO detection script..."
if [ -f "scripts/detect_otg_mode.sh" ]; then
    sudo cp scripts/detect_otg_mode.sh /usr/local/bin/detect_otg_mode.sh
    sudo chmod +x /usr/local/bin/detect_otg_mode.sh
    echo "✓ Detection script installed"
else
    echo "⚠ detect_otg_mode.sh not found in scripts/"
fi

# Step 3: Install configuration script
echo ""
echo "Step 3: Installing USB mode configuration script..."
if [ -f "scripts/configure_usb_mode.sh" ]; then
    sudo cp scripts/configure_usb_mode.sh /usr/local/bin/configure_usb_mode.sh
    sudo chmod +x /usr/local/bin/configure_usb_mode.sh
    echo "✓ Configuration script installed"
else
    echo "⚠ configure_usb_mode.sh not found in scripts/"
fi

# Step 4: Install systemd service
echo ""
echo "Step 4: Installing systemd service..."
if [ -f "scripts/pwnagotchi-otg-detection.service" ]; then
    sudo cp scripts/pwnagotchi-otg-detection.service /etc/systemd/system/
    sudo systemctl daemon-reload
    sudo systemctl enable pwnagotchi-otg-detection.service
    echo "✓ Systemd service installed and enabled"
else
    echo "⚠ Service file not found"
fi

# Step 5: Install Python plugin
echo ""
echo "Step 5: Installing Python plugin..."
PLUGIN_DIR=""
VENV_PYTHON="/home/pi/.pwn/bin/python3"

# Find plugin directory
if [ -f "$VENV_PYTHON" ]; then
    PLUGIN_DIR=$($VENV_PYTHON -c "import pwnagotchi.plugins; import os; print(os.path.dirname(pwnagotchi.plugins.__file__))" 2>/dev/null)/default
fi

if [ ! -d "$PLUGIN_DIR" ]; then
    for dir in "/home/pi/.pwn/lib/python3.11/site-packages/pwnagotchi/plugins/default" \
               "/home/pi/.pwn/lib/python3.10/site-packages/pwnagotchi/plugins/default" \
               "/usr/local/lib/python3.11/dist-packages/pwnagotchi/plugins/default" \
               "/usr/local/lib/python3.10/dist-packages/pwnagotchi/plugins/default"; do
        if [ -d "$dir" ]; then
            PLUGIN_DIR="$dir"
            break
        fi
    done
fi

if [ -d "$PLUGIN_DIR" ] && [ -f "otg_mode_detector.py" ]; then
    sudo cp otg_mode_detector.py "$PLUGIN_DIR/"
    sudo chown root:root "$PLUGIN_DIR/otg_mode_detector.py"
    sudo chmod 644 "$PLUGIN_DIR/otg_mode_detector.py"
    echo "✓ Plugin installed to $PLUGIN_DIR"
else
    echo "⚠ Plugin directory not found or plugin file missing"
fi

# Step 6: Update configuration
echo ""
echo "Step 6: Updating configuration..."
CONFIG_FILE="/etc/pwnagotchi/config.toml"
if [ ! -f "$CONFIG_FILE" ]; then
    CONFIG_FILE="/root/config.toml"
fi

if [ -f "$CONFIG_FILE" ]; then
    # Add OTG detection config if not present
    if ! grep -q "\[main.otg_detection\]" "$CONFIG_FILE" 2>/dev/null; then
        sudo bash -c "cat >> $CONFIG_FILE << 'EOF'

[main.otg_detection]
enabled = true
gpio_pin = 5
detection_delay = 2
log_level = \"INFO\"
log_file = \"/var/log/pwnagotchi/otg_mode_detector.log\"
EOF"
        echo "✓ OTG detection config added"
    fi
    
    # Enable plugin if not present
    if ! grep -q "\[main.plugins.otg_mode_detector\]" "$CONFIG_FILE" 2>/dev/null; then
        sudo bash -c "cat >> $CONFIG_FILE << 'EOF'

[main.plugins.otg_mode_detector]
enabled = true
EOF"
        echo "✓ Plugin enabled in config"
    fi
else
    echo "⚠ Config file not found: $CONFIG_FILE"
fi

# Step 7: Restart services
echo ""
echo "Step 7: Restarting services..."
sudo systemctl restart pwnagotchi-otg-detection.service 2>/dev/null || true
sudo systemctl restart pwnagotchi
sleep 3

echo ""
echo "=========================================="
echo "Installation Complete!"
echo "=========================================="
echo ""
echo "Check status:"
echo "  sudo systemctl status pwnagotchi-otg-detection.service"
echo "  sudo systemctl status pwnagotchi"
echo ""
echo "View logs:"
echo "  tail -f /var/log/pwnagotchi/otg_detection.log"
echo "  tail -f /var/log/pwnagotchi/otg_mode_detector.log"
echo ""


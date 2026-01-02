#!/bin/bash
# Check if USB WiFi dongle was detected and used
# Run this on the Pwnagotchi

echo "=========================================="
echo "USB WiFi Dongle Detection Check"
echo "=========================================="
echo ""

# Check OTG mode detection logs
echo "1. OTG Mode Detection Logs:"
echo "   --- /var/log/pwnagotchi/otg_detection.log ---"
if [ -f /var/log/pwnagotchi/otg_detection.log ]; then
    echo "   Recent entries:"
    tail -20 /var/log/pwnagotchi/otg_detection.log | grep -E "(host|gadget|GPIO|mode)" || echo "   No relevant entries"
    echo ""
    echo "   Mode detection results:"
    grep -E "Detected mode:|Mode written|OTG mode detection complete" /var/log/pwnagotchi/otg_detection.log | tail -5
else
    echo "   Log file not found"
fi

echo ""
echo "   Current mode file:"
if [ -f /tmp/otg_mode ]; then
    echo "   /tmp/otg_mode contains: $(cat /tmp/otg_mode)"
else
    echo "   /tmp/otg_mode not found"
fi

echo ""

# Check USB configuration logs
echo "2. USB Configuration Logs:"
echo "   --- /var/log/pwnagotchi/otg_config.log ---"
if [ -f /var/log/pwnagotchi/otg_config.log ]; then
    echo "   USB devices detected:"
    grep -A 5 "USB devices detected:" /var/log/pwnagotchi/otg_config.log | tail -10
    echo ""
    echo "   USB WiFi adapters found:"
    grep -i "USB WiFi adapter\|Found USB WiFi" /var/log/pwnagotchi/otg_config.log
    echo ""
    echo "   Network interfaces:"
    grep -i "Available network interfaces\|Found USB WiFi adapter:" /var/log/pwnagotchi/otg_config.log
else
    echo "   Log file not found"
fi

echo ""

# Check systemd service logs
echo "3. Systemd Service Logs:"
echo "   --- journalctl -u pwnagotchi-otg-detection.service ---"
journalctl -u pwnagotchi-otg-detection.service --no-pager -n 30 2>/dev/null | tail -20 || echo "   Service logs not available"

echo ""

# Check current USB devices
echo "4. Current USB Devices:"
if command -v lsusb >/dev/null 2>&1; then
    echo "   USB devices connected:"
    lsusb
    echo ""
    echo "   WiFi adapters (by vendor/device):"
    lsusb | grep -i -E "network|wireless|wifi|802.11|ralink|realtek|atheros|broadcom" || echo "   No obvious WiFi adapters found in lsusb"
else
    echo "   lsusb not available"
fi

echo ""

# Check network interfaces
echo "5. Network Interfaces:"
echo "   All interfaces:"
ip link show | grep -E "^[0-9]+:" | awk '{print "   " $0}'
echo ""
echo "   WiFi interfaces (wlan*):"
ip link show | grep -E "^[0-9]+:.*wlan" || echo "   No wlan interfaces found"
echo ""
echo "   Interface details:"
for iface in $(ip link show | grep -oE "wlan[0-9]+|wlx[0-9a-f]+|wlp[0-9a-f]+"); do
    echo "   --- $iface ---"
    ip addr show $iface 2>/dev/null | head -3
    # Check if it's a USB device
    if [ -e "/sys/class/net/$iface/device/subsystem" ]; then
        subsystem=$(readlink "/sys/class/net/$iface/device/subsystem" 2>/dev/null)
        if [[ "$subsystem" == *"usb"* ]]; then
            echo "   ✓ This is a USB device"
            driver_path="/sys/class/net/$iface/device/driver"
            if [ -e "$driver_path" ]; then
                driver=$(basename $(readlink "$driver_path" 2>/dev/null))
                echo "   Driver: $driver"
            fi
        fi
    fi
    echo ""
done

echo ""

# Check dmesg for USB/WiFi messages
echo "6. Kernel Messages (dmesg):"
echo "   USB device connections:"
dmesg | grep -i "usb.*new.*device\|usb.*attach" | tail -10 || echo "   No recent USB device messages"
echo ""
echo "   WiFi adapter detection:"
dmesg | grep -i -E "wlan|wireless|802.11|rtl|ath|brcm" | tail -10 || echo "   No WiFi-related messages"

echo ""

# Check if USB WiFi is being used by pwnagotchi
echo "7. Pwnagotchi Configuration:"
if [ -f /etc/pwnagotchi/config.toml ]; then
    CONFIG_FILE="/etc/pwnagotchi/config.toml"
elif [ -f /etc/pwnagotchi/default.toml ]; then
    CONFIG_FILE="/etc/pwnagotchi/default.toml"
else
    CONFIG_FILE=""
fi

if [ -n "$CONFIG_FILE" ]; then
    echo "   Configured interface:"
    grep "^iface" "$CONFIG_FILE" | head -1 || echo "   Not found in config"
    echo ""
    echo "   OTG detection enabled:"
    grep -A 2 "^\[main.otg_detection\]" "$CONFIG_FILE" | grep "enabled" || echo "   Not configured"
fi

echo ""

# Check bettercap/pwnagotchi logs if available
echo "8. Pwnagotchi Runtime Logs:"
if [ -f /etc/pwnagotchi/log/pwnagotchi.log ]; then
    echo "   Recent WiFi interface mentions:"
    grep -i "wlan\|interface\|wifi" /etc/pwnagotchi/log/pwnagotchi.log | tail -5 || echo "   No relevant entries"
fi

echo ""
echo "=========================================="
echo "Summary"
echo "=========================================="
echo ""

# Determine if USB WiFi was detected
USB_WIFI_FOUND=false
WIFI_INTERFACES=$(ip link show | grep -oE "wlan[0-9]+|wlx[0-9a-f]+|wlp[0-9a-f]+" | head -1)

if [ -n "$WIFI_INTERFACES" ]; then
    for iface in $WIFI_INTERFACES; do
        if [ -e "/sys/class/net/$iface/device/subsystem" ]; then
            subsystem=$(readlink "/sys/class/net/$iface/device/subsystem" 2>/dev/null)
            if [[ "$subsystem" == *"usb"* ]]; then
                USB_WIFI_FOUND=true
                echo "✓ USB WiFi adapter detected: $iface"
                break
            fi
        fi
    done
fi

if [ "$USB_WIFI_FOUND" = false ]; then
    if [ -n "$WIFI_INTERFACES" ]; then
        echo "⚠ WiFi interface(s) found but may not be USB: $WIFI_INTERFACES"
    else
        echo "✗ No WiFi interfaces found"
    fi
fi

# Check mode
CURRENT_MODE=$(cat /tmp/otg_mode 2>/dev/null || echo "unknown")
echo ""
if [ "$CURRENT_MODE" = "host" ]; then
    echo "✓ OTG mode: HOST (expected for WiFi dongle)"
elif [ "$CURRENT_MODE" = "gadget" ]; then
    echo "⚠ OTG mode: GADGET (unexpected if WiFi dongle is connected)"
    echo "  GPIO may not be detecting correctly, or dongle not in OTG adapter"
else
    echo "? OTG mode: $CURRENT_MODE (unknown)"
fi

echo ""
echo "For more details, check:"
echo "  tail -f /var/log/pwnagotchi/otg_*.log"
echo "  journalctl -u pwnagotchi-otg-detection.service -f"



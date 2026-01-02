#!/bin/bash
# Capture boot-time system state for troubleshooting
# This runs early in boot to capture state before things change

LOG_DIR="/var/log/pwnagotchi"
BOOT_LOG="${LOG_DIR}/boot_state.log"

# Create log directory
mkdir -p "${LOG_DIR}"

{
    echo "=========================================="
    echo "Boot State Capture"
    echo "Timestamp: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "=========================================="
    echo ""
    
    echo "=== System Information ==="
    echo "Hostname: $(hostname 2>/dev/null || echo 'unknown')"
    echo "Kernel: $(uname -r 2>/dev/null || echo 'unknown')"
    echo "Uptime: $(uptime -p 2>/dev/null || echo 'unknown')"
    echo ""
    
    echo "=== GPIO State (GPIO 5) ==="
    # Try sysfs
    if [ -f "/sys/class/gpio/gpio5/value" ]; then
        SYSFS_VALUE=$(cat /sys/class/gpio/gpio5/value 2>/dev/null || echo "read failed")
        echo "Sysfs value: ${SYSFS_VALUE}"
    else
        echo "Sysfs: GPIO 5 not exported"
        # Try to export
        if echo "5" > /sys/class/gpio/export 2>/dev/null; then
            sleep 0.2
            if [ -f "/sys/class/gpio/gpio5/value" ]; then
                SYSFS_VALUE=$(cat /sys/class/gpio/gpio5/value 2>/dev/null || echo "read failed")
                echo "Sysfs value (after export): ${SYSFS_VALUE}"
            fi
        else
            echo "Sysfs: Could not export GPIO 5"
        fi
    fi
    
    # Try Python
    if command -v python3 >/dev/null 2>&1 && python3 -c "import RPi.GPIO" 2>/dev/null; then
        PYTHON_VALUE=$(python3 << 'PYEOF'
import RPi.GPIO as GPIO
import time
try:
    GPIO.setmode(GPIO.BCM)
    GPIO.setup(5, GPIO.IN, pull_up_down=GPIO.PUD_UP)
    time.sleep(0.2)
    value = GPIO.input(5)
    GPIO.cleanup()
    print(value)
except Exception as e:
    print(f"Error: {e}")
PYEOF
)
        echo "Python RPi.GPIO value: ${PYTHON_VALUE}"
    else
        echo "Python: Not available or RPi.GPIO not installed"
    fi
    echo ""
    
    echo "=== USB Devices ==="
    if command -v lsusb >/dev/null 2>&1; then
        lsusb 2>&1 || echo "lsusb failed"
    else
        echo "lsusb not available"
    fi
    echo ""
    
    echo "=== Network Interfaces ==="
    ip link show 2>&1 | head -20 || echo "ip link show failed"
    echo ""
    
    echo "=== USB Modules ==="
    lsmod | grep -E "dwc2|g_ether|g_mass_storage" || echo "No USB gadget modules loaded"
    echo ""
    
    echo "=== Kernel Messages (USB/WiFi) ==="
    dmesg 2>/dev/null | grep -iE "usb|wifi|wlan|wireless" | tail -30 || echo "No relevant dmesg messages"
    echo ""
    
    echo "=== Current OTG Mode File ==="
    if [ -f /tmp/otg_mode ]; then
        echo "Mode: $(cat /tmp/otg_mode)"
    else
        echo "Mode file does not exist yet"
    fi
    echo ""
    
    echo "Capture completed at: $(date '+%Y-%m-%d %H:%M:%S')"
} >> "${BOOT_LOG}" 2>&1



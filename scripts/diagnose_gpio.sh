#!/bin/bash
# GPIO Diagnostic Script
# Helps troubleshoot GPIO access issues

echo "=========================================="
echo "GPIO Diagnostic Tool"
echo "=========================================="
echo ""

GPIO_PIN=${1:-5}
echo "Testing GPIO pin: ${GPIO_PIN}"
echo ""

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
    echo "This script requires root privileges."
    echo "Please run with: sudo bash diagnose_gpio.sh [GPIO_PIN]"
    exit 1
fi

# Check sysfs GPIO
echo "1. Checking sysfs GPIO interface..."
if [ -d "/sys/class/gpio" ]; then
    echo "   ✓ /sys/class/gpio exists"
    
    if [ -d "/sys/class/gpio/gpio${GPIO_PIN}" ]; then
        echo "   ✓ GPIO ${GPIO_PIN} is already exported"
        if [ -f "/sys/class/gpio/gpio${GPIO_PIN}/value" ]; then
            CURRENT_VALUE=$(cat "/sys/class/gpio/gpio${GPIO_PIN}/value" 2>/dev/null || echo "read failed")
            echo "   Current value: ${CURRENT_VALUE}"
        else
            echo "   ✗ value file not accessible"
        fi
    else
        echo "   - GPIO ${GPIO_PIN} not exported, attempting export..."
        if echo "${GPIO_PIN}" > /sys/class/gpio/export 2>/dev/null; then
            sleep 0.2
            if [ -f "/sys/class/gpio/gpio${GPIO_PIN}/value" ]; then
                VALUE=$(cat "/sys/class/gpio/gpio${GPIO_PIN}/value" 2>/dev/null || echo "read failed")
                echo "   ✓ Export successful, value: ${VALUE}"
            else
                echo "   ✗ Export succeeded but value file not accessible"
            fi
        else
            echo "   ✗ Export failed (GPIO may be in use or not available)"
        fi
    fi
else
    echo "   ✗ /sys/class/gpio does not exist"
fi

echo ""

# Check Python/RPi.GPIO
echo "2. Checking Python/RPi.GPIO..."
if command -v python3 >/dev/null 2>&1; then
    echo "   ✓ python3 found"
    
    if python3 -c "import RPi.GPIO" 2>/dev/null; then
        echo "   ✓ RPi.GPIO module available"
        
        echo "   Testing GPIO read..."
        python3 << EOF
import RPi.GPIO as GPIO
import time
import sys

try:
    GPIO.setmode(GPIO.BCM)
    GPIO.setup(${GPIO_PIN}, GPIO.IN, pull_up_down=GPIO.PUD_UP)
    time.sleep(0.2)
    value = GPIO.input(${GPIO_PIN})
    GPIO.cleanup()
    print(f"   ✓ GPIO read successful: {value} ({'HIGH' if value else 'LOW'})")
    sys.exit(0)
except Exception as e:
    print(f"   ✗ GPIO read failed: {e}")
    sys.exit(1)
EOF
        PYTHON_RESULT=$?
        if [ $PYTHON_RESULT -ne 0 ]; then
            echo "   ✗ Python GPIO test failed"
        fi
    else
        echo "   ✗ RPi.GPIO module not available"
        echo "   Install with: pip3 install RPi.GPIO"
    fi
else
    echo "   ✗ python3 not found"
fi

echo ""

# Check gpiod (alternative GPIO library)
echo "3. Checking gpiod (libgpiod)..."
if command -v gpioset >/dev/null 2>&1 && command -v gpioget >/dev/null 2>&1; then
    echo "   ✓ gpiod tools available"
    echo "   Note: gpiod uses different pin numbering (chip/line format)"
else
    echo "   - gpiod tools not available (optional)"
fi

echo ""

# Check permissions
echo "4. Checking permissions..."
if [ -w "/sys/class/gpio/export" ] 2>/dev/null; then
    echo "   ✓ Can write to /sys/class/gpio/export"
else
    echo "   ✗ Cannot write to /sys/class/gpio/export (need root)"
fi

echo ""

# Recommendations
echo "=========================================="
echo "Recommendations"
echo "=========================================="
echo ""

if [ ! -d "/sys/class/gpio" ]; then
    echo "• Enable GPIO in device tree/config.txt"
    echo "  Add to /boot/firmware/config.txt:"
    echo "    gpio=5=ip,pu  # Configure GPIO 5 as input with pull-up"
fi

if ! python3 -c "import RPi.GPIO" 2>/dev/null; then
    echo "• Install RPi.GPIO: pip3 install RPi.GPIO"
fi

echo ""
echo "• If GPIO hardware isn't connected yet, you can set mode manually:"
echo "  sudo bash -c 'echo \"gadget\" > /etc/pwnagotchi/otg_mode_override'"
echo "  or"
echo "  sudo bash -c 'echo \"host\" > /etc/pwnagotchi/otg_mode_override'"
echo ""
echo "• Check hardware connection:"
echo "  - GPIO pin ${GPIO_PIN} (BCM) = Physical pin 29"
echo "  - Connect to OTG adapter ground detection circuit"
echo ""



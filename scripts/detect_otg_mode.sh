#!/bin/bash
# OTG Mode Detection Script
# Detects USB operation mode (gadget vs host) using OTG adapter ground pin state
# HIGH (floating) = Gadget mode (PC connected via OTG)
# LOW (grounded) = Host mode (WiFi dongle in OTG adapter)

set -e

# Configuration
GPIO_PIN=${GPIO_PIN:-5}  # Default GPIO 5, can be overridden
DETECTION_DELAY=${DETECTION_DELAY:-2}  # Seconds to wait for stable reading
LOG_DIR="/var/log/pwnagotchi"
LOG_FILE="${LOG_DIR}/otg_detection.log"
MODE_FILE="/tmp/otg_mode"

# Create log directory if it doesn't exist
mkdir -p "${LOG_DIR}"

# Logging function
log_message() {
    local level=$1
    shift
    local message="$@"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] [${level}] ${message}" >> "${LOG_FILE}"
}

# Function to read GPIO pin state
read_gpio() {
    local pin=$1
    local value
    
    # Try using sysfs GPIO interface
    if [ -d "/sys/class/gpio/gpio${pin}" ]; then
        # GPIO already exported, check if direction file exists
        if [ -f "/sys/class/gpio/gpio${pin}/direction" ]; then
            # Set as input with pull-up (in case it was changed)
            echo "in" > "/sys/class/gpio/gpio${pin}/direction" 2>/dev/null || true
            sleep 0.1
        fi
        value=$(cat "/sys/class/gpio/gpio${pin}/value" 2>/dev/null || echo "-1")
    else
        # Export GPIO pin
        if echo "${pin}" > /sys/class/gpio/export 2>/dev/null; then
            sleep 0.2  # Wait for GPIO to be ready
            
            # Check if direction file exists before writing
            if [ -f "/sys/class/gpio/gpio${pin}/direction" ]; then
                # Set as input with pull-up
                echo "in" > "/sys/class/gpio/gpio${pin}/direction" 2>/dev/null || true
                sleep 0.1
            fi
            
            # Read value
            if [ -f "/sys/class/gpio/gpio${pin}/value" ]; then
                value=$(cat "/sys/class/gpio/gpio${pin}/value" 2>/dev/null || echo "-1")
            else
                value="-1"
            fi
        else
            # Export failed
            value="-1"
        fi
    fi
    
    echo "${value}"
}

# Function to detect mode using Python (fallback if sysfs fails)
detect_with_python() {
    local pin=$1
    local delay=$2
    python3 << PYEOF
import RPi.GPIO as GPIO
import time
import sys

try:
    GPIO.setmode(GPIO.BCM)
    GPIO.setup(${pin}, GPIO.IN, pull_up_down=GPIO.PUD_UP)
    time.sleep(${delay})
    value = GPIO.input(${pin})
    GPIO.cleanup()
    # Return the value (0 or 1, not exit code)
    print(value)
    sys.exit(0)
except Exception as e:
    print(f"Error: {e}", file=sys.stderr)
    sys.exit(1)
PYEOF
}

log_message "INFO" "=========================================="
log_message "INFO" "Starting OTG mode detection"
log_message "INFO" "GPIO pin: ${GPIO_PIN} (BCM numbering)"
log_message "INFO" "Detection delay: ${DETECTION_DELAY} seconds"
log_message "INFO" "Timestamp: $(date '+%Y-%m-%d %H:%M:%S')"
log_message "INFO" "=========================================="

# Log system information
log_message "INFO" "System information:"
log_message "INFO" "  Hostname: $(hostname 2>/dev/null || echo 'unknown')"
log_message "INFO" "  Uptime: $(uptime -p 2>/dev/null || echo 'unknown')"
log_message "INFO" "  Kernel: $(uname -r 2>/dev/null || echo 'unknown')"

# Wait for stable reading
log_message "INFO" "Waiting ${DETECTION_DELAY} seconds for stable GPIO reading..."
sleep "${DETECTION_DELAY}"

# Try to read GPIO pin
GPIO_VALUE=$(read_gpio "${GPIO_PIN}")

# If sysfs method failed, try Python method
if [ "${GPIO_VALUE}" = "-1" ] || [ -z "${GPIO_VALUE}" ]; then
    log_message "WARNING" "Sysfs GPIO read failed (value: ${GPIO_VALUE}), trying Python method"
    log_message "INFO" "Python method details:"
    log_message "INFO" "  Python3 available: $(command -v python3 >/dev/null 2>&1 && echo 'yes' || echo 'no')"
    
    if command -v python3 >/dev/null 2>&1; then
        # Check if RPi.GPIO is available
        if python3 -c "import RPi.GPIO" 2>/dev/null; then
            log_message "INFO" "  RPi.GPIO module: available"
            log_message "INFO" "  Attempting Python GPIO read..."
            # Capture both stdout (value) and stderr (errors)
            PYTHON_OUTPUT=$(detect_with_python "${GPIO_PIN}" "${DETECTION_DELAY}" 2>>"${LOG_FILE}")
            PYTHON_EXIT=$?
            log_message "INFO" "  Python exit code: ${PYTHON_EXIT}"
            log_message "INFO" "  Python output: '${PYTHON_OUTPUT}'"
            
            if [ $PYTHON_EXIT -eq 0 ] && [ -n "$PYTHON_OUTPUT" ]; then
                GPIO_VALUE=$(echo "$PYTHON_OUTPUT" | tail -1 | tr -d '[:space:]')
                log_message "INFO" "Python GPIO read successful: ${GPIO_VALUE}"
            else
                log_message "ERROR" "Python GPIO read failed (exit code: $PYTHON_EXIT, output: '${PYTHON_OUTPUT}')"
                GPIO_VALUE="-1"
            fi
        else
            log_message "ERROR" "RPi.GPIO module not available"
            log_message "INFO" "Install with: pip3 install RPi.GPIO"
            log_message "INFO" "Checking Python path:"
            python3 -c "import sys; [print(f'  {p}') for p in sys.path]" 2>>"${LOG_FILE}" || true
            GPIO_VALUE="-1"
        fi
    else
        log_message "ERROR" "Python3 not available, cannot read GPIO"
        GPIO_VALUE="-1"
    fi
fi

# Determine mode based on GPIO state
if [ "${GPIO_VALUE}" = "1" ]; then
    MODE="gadget"
    STATE="HIGH"
    EXIT_CODE=0
elif [ "${GPIO_VALUE}" = "0" ]; then
    MODE="host"
    STATE="LOW"
    EXIT_CODE=1
else
    log_message "ERROR" "Invalid GPIO value: ${GPIO_VALUE}"
    log_message "WARNING" "GPIO detection failed - checking for fallback mode file"
    
    # Check if there's a manually set mode file
    FALLBACK_MODE_FILE="/etc/pwnagotchi/otg_mode_override"
    if [ -f "${FALLBACK_MODE_FILE}" ]; then
        FALLBACK_MODE=$(cat "${FALLBACK_MODE_FILE}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')
        if [ "${FALLBACK_MODE}" = "gadget" ] || [ "${FALLBACK_MODE}" = "host" ]; then
            MODE="${FALLBACK_MODE}"
            if [ "${MODE}" = "gadget" ]; then
                STATE="FALLBACK"
                EXIT_CODE=0
            else
                STATE="FALLBACK"
                EXIT_CODE=1
            fi
            log_message "INFO" "Using fallback mode from ${FALLBACK_MODE_FILE}: ${MODE}"
        else
            log_message "ERROR" "Invalid fallback mode in ${FALLBACK_MODE_FILE}: ${FALLBACK_MODE}"
            # Default to gadget mode if GPIO fails and no valid fallback
            MODE="gadget"
            STATE="DEFAULT"
            EXIT_CODE=0
            log_message "WARNING" "Defaulting to gadget mode due to GPIO failure"
        fi
    else
        # Default to gadget mode if GPIO fails
        MODE="gadget"
        STATE="DEFAULT"
        EXIT_CODE=0
        log_message "WARNING" "GPIO detection failed, defaulting to gadget mode"
        log_message "INFO" "To set mode manually, create ${FALLBACK_MODE_FILE} with 'gadget' or 'host'"
    fi
fi

# Log detection results
log_message "INFO" "=========================================="
log_message "INFO" "Detection Results:"
log_message "INFO" "  GPIO pin ${GPIO_PIN} state: ${STATE}"
log_message "INFO" "  Raw GPIO value: ${GPIO_VALUE}"
log_message "INFO" "  Detected mode: ${MODE}"
log_message "INFO" "  Exit code: ${EXIT_CODE} (0=gadget, 1=host)"
log_message "INFO" "=========================================="

# Write mode to file for other services
echo "${MODE}" > "${MODE_FILE}"
log_message "INFO" "Mode written to ${MODE_FILE}: ${MODE}"

# Log additional context
log_message "INFO" "Additional context:"
if [ "${MODE}" = "gadget" ]; then
    log_message "INFO" "  Expected: USB gadget interface (usb0) should appear"
    log_message "INFO" "  Use case: PC connectivity via USB"
elif [ "${MODE}" = "host" ]; then
    log_message "INFO" "  Expected: USB devices should be detected"
    log_message "INFO" "  Use case: External USB WiFi dongle"
fi

log_message "INFO" "OTG mode detection complete: ${MODE}"
log_message "INFO" "Detection finished at: $(date '+%Y-%m-%d %H:%M:%S')"

exit ${EXIT_CODE}


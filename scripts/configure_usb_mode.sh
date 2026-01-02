#!/bin/bash
# USB Mode Configuration Script
# Configures USB gadget or host mode based on detected OTG mode

set -e

# Configuration
LOG_DIR="/var/log/pwnagotchi"
LOG_FILE="${LOG_DIR}/otg_config.log"
CONFIG_FILE="/boot/firmware/config.txt"
CONFIG_FILE_ALT="/boot/config.txt"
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

# Get mode from argument or file
MODE=${1:-$(cat "${MODE_FILE}" 2>/dev/null || echo "")}

if [ -z "${MODE}" ]; then
    log_message "ERROR" "No mode specified and ${MODE_FILE} not found"
    exit 1
fi

log_message "INFO" "=========================================="
log_message "INFO" "USB Mode Configuration Started"
log_message "INFO" "Mode: ${MODE}"
log_message "INFO" "Timestamp: $(date '+%Y-%m-%d %H:%M:%S')"
log_message "INFO" "=========================================="

# Log current system state before configuration
log_message "INFO" "System state before configuration:"
log_message "INFO" "  Current USB modules loaded:"
lsmod | grep -E "dwc2|g_ether|g_mass_storage" | while read -r line; do
    log_message "INFO" "    ${line}"
done || log_message "INFO" "    None"
log_message "INFO" "  Current network interfaces:"
ip link show 2>/dev/null | grep -E "^[0-9]+:" | while read -r line; do
    log_message "INFO" "    ${line}"
done || log_message "WARNING" "    Could not list interfaces"

if [ "${MODE}" = "gadget" ]; then
    log_message "INFO" "=== Configuring USB Gadget Mode ==="
    
    # Determine config file location
    if [ -f "${CONFIG_FILE}" ]; then
        CONFIG="${CONFIG_FILE}"
    elif [ -f "${CONFIG_FILE_ALT}" ]; then
        CONFIG="${CONFIG_FILE_ALT}"
    else
        log_message "WARNING" "Config file not found, creating ${CONFIG_FILE}"
        mkdir -p "$(dirname "${CONFIG_FILE}")"
        CONFIG="${CONFIG_FILE}"
    fi
    
    # Enable dwc2 overlay if not present
    if ! grep -q "^dtoverlay=dwc2" "${CONFIG}" 2>/dev/null; then
        log_message "INFO" "Adding dtoverlay=dwc2 to ${CONFIG}"
        echo "dtoverlay=dwc2" >> "${CONFIG}"
    else
        log_message "INFO" "dtoverlay=dwc2 already present in ${CONFIG}"
    fi
    
    # Load dwc2 module if not loaded
    if ! lsmod | grep -q "^dwc2"; then
        log_message "INFO" "Loading dwc2 module"
        modprobe dwc2 2>>"${LOG_FILE}" || log_message "WARNING" "Failed to load dwc2 module"
    else
        log_message "INFO" "dwc2 module already loaded"
    fi
    
    # Load g_ether module if not loaded
    if ! lsmod | grep -q "^g_ether"; then
        log_message "INFO" "Loading g_ether module"
        modprobe g_ether 2>>"${LOG_FILE}" || log_message "WARNING" "Failed to load g_ether module"
    else
        log_message "INFO" "g_ether module already loaded"
    fi
    
    # Wait for usb0 interface to appear
    log_message "INFO" "Waiting for usb0 interface..."
    for i in {1..10}; do
        if ip link show usb0 >/dev/null 2>&1; then
            log_message "INFO" "usb0 interface detected"
            break
        fi
        sleep 1
    done
    
    # Check interface status
    if ip link show usb0 >/dev/null 2>&1; then
        INTERFACE_INFO=$(ip addr show usb0 2>/dev/null || echo "No address configured")
        log_message "INFO" "usb0 interface status: ${INTERFACE_INFO}"
    else
        log_message "WARNING" "usb0 interface not found after waiting"
    fi
    
    # Unload modules that might conflict with gadget mode
    if lsmod | grep -q "^g_mass_storage"; then
        log_message "INFO" "Unloading g_mass_storage module"
        modprobe -r g_mass_storage 2>>"${LOG_FILE}" || true
    fi
    
    log_message "INFO" "USB Gadget mode configuration complete"
    log_message "INFO" "Final state - USB modules:"
    lsmod | grep -E "dwc2|g_ether" | while read -r line; do
        log_message "INFO" "  ${line}"
    done || log_message "WARNING" "  Expected modules not loaded"
    log_message "INFO" "Final state - usb0 interface:"
    if ip link show usb0 >/dev/null 2>&1; then
        ip addr show usb0 2>/dev/null | while read -r line; do
            log_message "INFO" "  ${line}"
        done
    else
        log_message "WARNING" "  usb0 interface not found"
    fi
    
elif [ "${MODE}" = "host" ]; then
    log_message "INFO" "=== Configuring USB Host Mode ==="
    
    # Unload gadget modules
    if lsmod | grep -q "^g_ether"; then
        log_message "INFO" "Unloading g_ether module"
        modprobe -r g_ether 2>>"${LOG_FILE}" || log_message "WARNING" "Failed to unload g_ether"
    fi
    
    if lsmod | grep -q "^g_mass_storage"; then
        log_message "INFO" "Unloading g_mass_storage module"
        modprobe -r g_mass_storage 2>>"${LOG_FILE}" || log_message "WARNING" "Failed to unload g_mass_storage"
    fi
    
    # Wait for USB devices to enumerate
    log_message "INFO" "Waiting for USB devices to enumerate..."
    sleep 3
    
    # Detect USB devices - comprehensive logging
    if command -v lsusb >/dev/null 2>&1; then
        USB_DEVICES=$(lsusb 2>/dev/null || echo "lsusb failed")
        log_message "INFO" "USB devices detected (lsusb output):"
        echo "${USB_DEVICES}" | while read -r line; do
            log_message "INFO" "  ${line}"
            # Check if it looks like a WiFi adapter
            if echo "${line}" | grep -qiE "network|wireless|wifi|802.11|ralink|realtek|atheros|broadcom|qualcomm"; then
                log_message "INFO" "    → Potential WiFi adapter detected in lsusb"
            fi
        done
        
        # Count USB devices
        USB_COUNT=$(echo "${USB_DEVICES}" | wc -l)
        log_message "INFO" "Total USB devices found: ${USB_COUNT}"
    else
        log_message "WARNING" "lsusb command not available"
    fi
    
    # Also check /sys/bus/usb/devices
    log_message "INFO" "Checking /sys/bus/usb/devices for USB devices..."
    if [ -d /sys/bus/usb/devices ]; then
        usb_dev_count=$(find /sys/bus/usb/devices -name "idVendor" 2>/dev/null | wc -l)
        log_message "INFO" "USB devices in /sys/bus/usb/devices: ${usb_dev_count}"
    fi
    
    # Check for USB WiFi adapters - comprehensive logging
    log_message "INFO" "Checking for USB WiFi adapters..."
    USB_WIFI_FOUND=false
    for interface in /sys/class/net/*; do
        ifname=$(basename "${interface}")
        if [[ "${ifname}" =~ ^(wlan|wlx|wlp)[0-9]+ ]]; then
            log_message "INFO" "Found WiFi interface: ${ifname}"
            
            # Get interface details
            if [ -e "${interface}/device" ]; then
                device_path=$(readlink "${interface}/device" 2>/dev/null || echo "")
                log_message "INFO" "  Device path: ${device_path}"
                
                # Check if it's a USB device
                if [ -e "${interface}/device/subsystem" ]; then
                    subsystem=$(readlink "${interface}/device/subsystem" 2>/dev/null || echo "")
                    log_message "INFO" "  Subsystem: ${subsystem}"
                    
                    if [[ "${subsystem}" == *"usb"* ]]; then
                        USB_WIFI_FOUND=true
                        driver_path="${interface}/device/driver"
                        if [ -e "${driver_path}" ]; then
                            driver=$(basename $(readlink "${driver_path}" 2>/dev/null || echo "unknown"))
                            log_message "INFO" "  ✓ USB WiFi adapter detected: ${ifname} (driver: ${driver})"
                            
                            # Get USB device info
                            usb_device_path="${interface}/device"
                            if [ -e "${usb_device_path}/idVendor" ] && [ -e "${usb_device_path}/idProduct" ]; then
                                vendor=$(cat "${usb_device_path}/idVendor" 2>/dev/null || echo "unknown")
                                product=$(cat "${usb_device_path}/idProduct" 2>/dev/null || echo "unknown")
                                log_message "INFO" "  USB Vendor:Product = ${vendor}:${product}"
                            fi
                        fi
                    else
                        log_message "INFO" "  ✗ Not a USB device (subsystem: ${subsystem})"
                    fi
                fi
                
                # Get driver info
                driver_path="${interface}/device/driver"
                if [ -e "${driver_path}" ]; then
                    driver=$(basename $(readlink "${driver_path}" 2>/dev/null || echo "unknown"))
                    log_message "INFO" "  Driver: ${driver}"
                fi
            fi
            
            # Get interface status
            interface_status=$(ip link show "${ifname}" 2>/dev/null | head -1 || echo "status unknown")
            log_message "INFO" "  Interface status: ${interface_status}"
        fi
    done
    
    if [ "$USB_WIFI_FOUND" = false ]; then
        log_message "WARNING" "No USB WiFi adapters found in host mode"
    fi
    
    # List all network interfaces with details
    log_message "INFO" "All network interfaces:"
    ip link show 2>/dev/null | while read -r line; do
        if [[ "$line" =~ ^[0-9]+: ]]; then
            log_message "INFO" "  ${line}"
        fi
    done
    
    # Check which interface pwnagotchi is configured to use
    log_message "INFO" "Checking pwnagotchi configuration for WiFi interface..."
    if [ -f /etc/pwnagotchi/config.toml ]; then
        CONFIG_IFACE=$(grep "^iface" /etc/pwnagotchi/config.toml 2>/dev/null | head -1 | awk '{print $3}' | tr -d '"' || echo "not found")
        log_message "INFO" "  Configured interface in config.toml: ${CONFIG_IFACE}"
    fi
    if [ -f /etc/pwnagotchi/default.toml ]; then
        DEFAULT_IFACE=$(grep "^iface" /etc/pwnagotchi/default.toml 2>/dev/null | head -1 | awk '{print $3}' | tr -d '"' || echo "not found")
        log_message "INFO" "  Default interface in default.toml: ${DEFAULT_IFACE}"
    fi
    
    # Check dmesg for USB-related messages - save more context
    log_message "INFO" "Recent USB/WiFi dmesg messages (last 50 lines):"
    dmesg | tail -50 | grep -iE "usb|wifi|wlan|wireless|802.11" | while read -r line; do
        log_message "INFO" "  ${line}"
    done || log_message "WARNING" "Could not read dmesg"
    
    # Create a summary for easy inspection - ensure directory exists
    mkdir -p "${LOG_DIR}"
    SUMMARY_FILE="${LOG_DIR}/usb_wifi_summary.txt"
    log_message "INFO" "Creating summary file: ${SUMMARY_FILE}"
    
    {
        echo "USB WiFi Detection Summary"
        echo "Generated: $(date)"
        echo "======================================"
        echo ""
        echo "OTG Mode: host"
        echo "Detection Time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo ""
        echo "=== USB Devices (lsusb) ==="
        if command -v lsusb >/dev/null 2>&1; then
            lsusb 2>&1 || echo "lsusb failed"
        else
            echo "lsusb not available"
        fi
        echo ""
        echo "=== Network Interfaces ==="
        ip link show 2>&1 | grep -E "^[0-9]+:" | awk '{print "  " $0}' || echo "  ip link show failed"
        echo ""
        echo "=== WiFi Interfaces ==="
        WIFI_FOUND=false
        for iface in $(ip link show 2>/dev/null | grep -oE "wlan[0-9]+|wlx[0-9a-f]+|wlp[0-9a-f]+" || true); do
            WIFI_FOUND=true
            echo "  Interface: ${iface}"
            ip addr show "${iface}" 2>/dev/null | head -3 | sed 's/^/    /' || echo "    (no details)"
        done
        if [ "$WIFI_FOUND" = false ]; then
            echo "  None found"
        fi
        echo ""
        echo "=== USB WiFi Adapter Detection ==="
        USB_WIFI_COUNT=0
        for iface in /sys/class/net/*; do
            ifname=$(basename "${iface}")
            if [[ "${ifname}" =~ ^(wlan|wlx|wlp)[0-9]+ ]]; then
                echo "  Checking ${ifname}..."
                if [ -e "${iface}/device/subsystem" ]; then
                    subsystem=$(readlink "${iface}/device/subsystem" 2>/dev/null || echo "unknown")
                    echo "    Subsystem: ${subsystem}"
                    if [[ "${subsystem}" == *"usb"* ]]; then
                        USB_WIFI_COUNT=$((USB_WIFI_COUNT + 1))
                        echo "    ✓ USB WiFi adapter detected"
                        if [ -e "${iface}/device/driver" ]; then
                            driver=$(basename $(readlink "${iface}/device/driver" 2>/dev/null || echo "unknown"))
                            echo "    Driver: ${driver}"
                        fi
                        if [ -e "${iface}/device/idVendor" ] && [ -e "${iface}/device/idProduct" ]; then
                            vendor=$(cat "${iface}/device/idVendor" 2>/dev/null || echo "unknown")
                            product=$(cat "${iface}/device/idProduct" 2>/dev/null || echo "unknown")
                            echo "    USB ID: ${vendor}:${product}"
                        fi
                    else
                        echo "    ✗ Not a USB device"
                    fi
                else
                    echo "    ✗ No device subsystem found"
                fi
            fi
        done
        echo ""
        echo "Total USB WiFi adapters found: ${USB_WIFI_COUNT}"
        echo ""
        echo "=== Kernel Messages (dmesg) ==="
        dmesg 2>/dev/null | grep -iE "usb.*wifi|wlan.*usb|wireless.*usb|802.11" | tail -20 || echo "  No relevant dmesg messages"
    } > "${SUMMARY_FILE}" 2>&1
    
    if [ -f "${SUMMARY_FILE}" ]; then
        log_message "INFO" "Summary saved to: ${SUMMARY_FILE}"
        log_message "INFO" "Summary file size: $(wc -l < "${SUMMARY_FILE}" 2>/dev/null || echo "0") lines"
    else
        log_message "ERROR" "Failed to create summary file: ${SUMMARY_FILE}"
    fi
    
    log_message "INFO" "USB Host mode configuration complete"
    log_message "INFO" "Final state - USB modules (should be unloaded):"
    lsmod | grep -E "g_ether|g_mass_storage" | while read -r line; do
        log_message "WARNING" "  ${line} (should be unloaded)"
    done || log_message "INFO" "  Gadget modules unloaded (expected)"
    log_message "INFO" "Final state - USB devices:"
    if command -v lsusb >/dev/null 2>&1; then
        USB_COUNT=$(lsusb 2>/dev/null | wc -l)
        log_message "INFO" "  Total USB devices: ${USB_COUNT}"
        lsusb 2>/dev/null | while read -r line; do
            log_message "INFO" "    ${line}"
        done
    fi
    log_message "INFO" "Final state - WiFi interfaces:"
    ip link show 2>/dev/null | grep -E "wlan|wlx|wlp" | while read -r line; do
        log_message "INFO" "  ${line}"
    done || log_message "WARNING" "  No WiFi interfaces found"
    
else
    log_message "ERROR" "Invalid mode: ${MODE} (expected 'gadget' or 'host')"
    exit 1
fi

log_message "INFO" "=========================================="
log_message "INFO" "USB mode configuration finished"
log_message "INFO" "Completed at: $(date '+%Y-%m-%d %H:%M:%S')"
log_message "INFO" "=========================================="


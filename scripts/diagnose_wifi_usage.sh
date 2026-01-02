#!/bin/bash
# Diagnostic script to log WiFi interface usage
# Run this periodically to track which interface is actually being used

LOG_FILE="/var/log/pwnagotchi/wifi_usage.log"
TIMESTAMP=$(date "+%Y-%m-%d %H:%M:%S")

log_message() {
    echo "[${TIMESTAMP}] $1" | sudo tee -a "${LOG_FILE}" > /dev/null
}

log_message "=========================================="
log_message "WiFi Interface Usage Diagnostic"
log_message "=========================================="

# 1. Check pwnagotchi config
log_message ""
log_message "1. Pwnagotchi Configuration:"
if [ -f /etc/pwnagotchi/config.toml ]; then
    CONFIG_IFACE=$(grep "^iface" /etc/pwnagotchi/config.toml 2>/dev/null | head -1 | awk -F'=' '{print $2}' | tr -d ' "\t')
    log_message "   Configured interface: ${CONFIG_IFACE}"
else
    log_message "   Config file not found"
fi

# 2. Check which interface bettercap/pwnagotchi is actually using
log_message ""
log_message "2. Active Pwnagotchi/Bettercap Process:"
BETTERCAP_PID=$(pgrep -f bettercap 2>/dev/null | head -1)
if [ -n "${BETTERCAP_PID}" ]; then
    log_message "   Bettercap PID: ${BETTERCAP_PID}"
    BETTERCAP_IFACE=$(ps aux | grep "[b]ettercap" | grep -oE "\-I [a-zA-Z0-9]+" | awk '{print $2}' | head -1)
    if [ -n "${BETTERCAP_IFACE}" ]; then
        log_message "   Bettercap interface: ${BETTERCAP_IFACE}"
    else
        log_message "   Bettercap interface: (not found in process args)"
    fi
    
    # Check network namespace or file descriptors
    if [ -d "/proc/${BETTERCAP_PID}/fd" ]; then
        log_message "   Open network-related file descriptors:"
        ls -l /proc/${BETTERCAP_PID}/fd 2>/dev/null | grep -E "socket|net" | head -5 | while read line; do
            log_message "     ${line}"
        done
    fi
else
    log_message "   Bettercap not running"
fi

# 3. Check all WiFi interfaces and their status
log_message ""
log_message "3. All WiFi Interfaces:"
for iface in /sys/class/net/*; do
    ifname=$(basename "${iface}")
    if [[ "${ifname}" =~ ^(wlan|wlx|wlp) ]]; then
        log_message "   --- ${ifname} ---"
        
        # Interface status
        STATE=$(cat "${iface}/operstate" 2>/dev/null || echo "unknown")
        log_message "     State: ${STATE}"
        
        # MAC address
        MAC=$(cat "${iface}/address" 2>/dev/null || echo "unknown")
        log_message "     MAC: ${MAC}"
        
        # Check if USB
        if [ -e "${iface}/device/subsystem" ]; then
            SUBSYSTEM=$(readlink "${iface}/device/subsystem" 2>/dev/null || echo "")
            if [[ "${SUBSYSTEM}" == *"usb"* ]]; then
                log_message "     Type: USB"
                
                # Get USB device info
                if [ -e "${iface}/device/idVendor" ] && [ -e "${iface}/device/idProduct" ]; then
                    VENDOR=$(cat "${iface}/device/idVendor" 2>/dev/null)
                    PRODUCT=$(cat "${iface}/device/idProduct" 2>/dev/null)
                    log_message "     USB Vendor:Product = ${VENDOR}:${PRODUCT}"
                fi
            else
                log_message "     Type: Onboard"
            fi
        else
            log_message "     Type: Onboard (no device subsystem)"
        fi
        
        # Driver
        if [ -e "${iface}/device/driver" ]; then
            DRIVER=$(basename $(readlink "${iface}/device/driver" 2>/dev/null || echo "unknown"))
            log_message "     Driver: ${DRIVER}"
        fi
        
        # IP address (if any)
        IP=$(ip addr show "${ifname}" 2>/dev/null | grep "inet " | awk '{print $2}' | head -1)
        if [ -n "${IP}" ]; then
            log_message "     IP: ${IP}"
        fi
        
        # Check if in monitor mode
        if iw dev "${ifname}" info 2>/dev/null | grep -q "type monitor"; then
            log_message "     Mode: Monitor"
        elif iw dev "${ifname}" info 2>/dev/null | grep -q "type managed"; then
            log_message "     Mode: Managed"
        fi
    fi
done

# 4. Check which interfaces are UP
log_message ""
log_message "4. Interfaces in UP state:"
ip link show | grep -E "^[0-9]+:.*state UP" | while read line; do
    IFACE=$(echo "${line}" | awk -F: '{print $2}' | awk '{print $1}')
    if [[ "${IFACE}" =~ ^(wlan|wlx|wlp) ]]; then
        log_message "   ${IFACE} is UP"
    fi
done

# 5. Check USB devices
log_message ""
log_message "5. USB WiFi Devices (lsusb):"
if command -v lsusb >/dev/null 2>&1; then
    lsusb | grep -i -E "network|wireless|wifi|802.11|ralink|realtek|atheros|broadcom" | while read line; do
        log_message "   ${line}"
    done || log_message "   No USB WiFi devices found in lsusb"
else
    log_message "   lsusb not available"
fi

# 6. Check dmesg for recent USB/WiFi events
log_message ""
log_message "6. Recent USB/WiFi Events (dmesg):"
dmesg | tail -30 | grep -i -E "usb.*new.*device|wlan|wireless|802.11" | tail -5 | while read line; do
    log_message "   ${line}"
done || log_message "   No recent USB/WiFi events"

# 7. Check what interface pwnagotchi process is using
log_message ""
log_message "7. Pwnagotchi Process Network Usage:"
PWNAGOTCHI_PID=$(pgrep -f "pwnagotchi.*--manual" 2>/dev/null | head -1)
if [ -n "${PWNAGOTCHI_PID}" ]; then
    log_message "   Pwnagotchi PID: ${PWNAGOTCHI_PID}"
    # Check network connections
    if command -v netstat >/dev/null 2>&1; then
        netstat -tulpn 2>/dev/null | grep "${PWNAGOTCHI_PID}" | head -5 | while read line; do
            log_message "     ${line}"
        done
    fi
fi

log_message ""
log_message "=========================================="


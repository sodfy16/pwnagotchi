# OTG Mode Detection Installation Guide

This guide explains how to install the OTG Mode Detection feature on a fresh Pwnagotchi installation.

## Overview

The OTG Mode Detection feature allows your Pwnagotchi to automatically detect whether it's connected to a PC (gadget mode) or has a USB WiFi dongle attached (host mode). It uses GPIO pin detection to determine the mode and configures the USB interface accordingly.

## Prerequisites

- Fresh Pwnagotchi installation
- SSH access to the Pwnagotchi
- Root/sudo access
- GPIO pin 5 available (configurable)

## Quick Installation

### Step 1: Transfer Files

From your local machine:

```bash
# Set Pi connection details (adjust as needed)
export PI_USER=pi
export PI_HOST=10.0.0.2

# Run the deployment script
./deploy.sh
```

Or manually:

```bash
scp -r scripts/ pwnagotchi/plugins/default/otg_mode_detector.py pi@10.0.0.2:/home/pi/pwnagotchi/
```

### Step 2: Install on Pi

SSH into the Pi and run:

```bash
cd /home/pi/pwnagotchi
sudo bash scripts/install_otg_detection.sh
```

That's it! The installation script will:
- Create log directories
- Install detection and configuration scripts
- Install systemd service
- Install Python plugin
- Update configuration
- Restart services

## Verification

Check that everything is working:

```bash
# Check service status
sudo systemctl status pwnagotchi-otg-detection.service

# Check detected mode
cat /tmp/otg_mode

# View logs
tail -f /var/log/pwnagotchi/otg_detection.log
tail -f /var/log/pwnagotchi/otg_mode_detector.log
```

## Configuration

The default configuration uses GPIO pin 5. To change this, edit `/etc/pwnagotchi/config.toml`:

```toml
[main.otg_detection]
gpio_pin = 5  # Change to your GPIO pin
detection_delay = 2
log_level = "INFO"
```

## Features

- **Automatic Mode Detection**: Detects gadget/host mode at boot
- **WiFi Display**: Shows active WiFi adapter (USB/onboard) on device screen
- **Comprehensive Logging**: All operations logged for troubleshooting
- **Runtime Monitoring**: Plugin monitors mode changes during operation

## Troubleshooting

See `DEPLOYMENT_GUIDE.md` for detailed troubleshooting steps.

## Hardware Setup

The OTG adapter's ground pin should be:
- **Floating (HIGH)** when connected to PC → Gadget mode
- **Grounded (LOW)** when WiFi dongle is plugged in → Host mode

Connect GPIO pin 5 (or your configured pin) to the OTG adapter's ground pin detection circuit.


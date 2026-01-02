# OTG Mode Detection - Deployment Guide

This guide provides detailed information about deploying OTG mode detection to a Pwnagotchi.

## Quick Installation

For a quick installation, see `INSTALL.md`.

## Prerequisites

1. SSH access to your Pwnagotchi
2. Root/sudo access
3. Files transferred to the Pi (use `deploy.sh` from local machine)

## Step-by-Step Manual Deployment

### Step 1: Create Log Directory

```bash
sudo mkdir -p /var/log/pwnagotchi
sudo chmod 755 /var/log/pwnagotchi
ls -ld /var/log/pwnagotchi
```

**Verify:** Directory exists and is writable

### Step 2: Deploy Detection Script

```bash
# Copy script
sudo cp scripts/detect_otg_mode.sh /usr/local/bin/detect_otg_mode.sh
sudo chmod +x /usr/local/bin/detect_otg_mode.sh

# Test
sudo /usr/local/bin/detect_otg_mode.sh
echo $?  # Should be 0 (gadget) or 1 (host)
cat /tmp/otg_mode
tail /var/log/pwnagotchi/otg_detection.log
```

**Verify:** Script runs, creates log, writes mode to /tmp/otg_mode

### Step 3: Deploy Configuration Script

```bash
# Copy script
sudo cp scripts/configure_usb_mode.sh /usr/local/bin/configure_usb_mode.sh
sudo chmod +x /usr/local/bin/configure_usb_mode.sh

# Test
MODE=$(cat /tmp/otg_mode)
sudo /usr/local/bin/configure_usb_mode.sh $MODE
tail /var/log/pwnagotchi/otg_config.log
```

**Verify:** Script runs, configures USB mode, creates log

### Step 4: Install Systemd Service

```bash
# Copy service file
sudo cp scripts/pwnagotchi-otg-detection.service /etc/systemd/system/

# Enable and test
sudo systemctl daemon-reload
sudo systemctl enable pwnagotchi-otg-detection.service
sudo systemctl start pwnagotchi-otg-detection.service
sudo systemctl status pwnagotchi-otg-detection.service
```

**Verify:** Service starts successfully, check journal logs

### Step 5: Deploy Python Plugin

```bash
# Find plugin directory
python3 -c "import pwnagotchi.plugins; import os; print(os.path.dirname(pwnagotchi.plugins.__file__))"

# Copy plugin (adjust path as needed)
sudo cp pwnagotchi/plugins/default/otg_mode_detector.py /usr/local/lib/python3.*/dist-packages/pwnagotchi/plugins/default/

# Test import
python3 -c "from pwnagotchi.plugins.default import otg_mode_detector; print('OK')"
```

**Verify:** Plugin imports without errors

### Step 6: Update Configuration

```bash
# Backup config
sudo cp /etc/pwnagotchi/config.toml /etc/pwnagotchi/config.toml.bak

# Add OTG detection section (edit manually or use script)
sudo nano /etc/pwnagotchi/config.toml

# Add these sections:
[main.otg_detection]
enabled = true
gpio_pin = 5
detection_delay = 2
log_level = "INFO"
log_file = "/var/log/pwnagotchi/otg_mode_detector.log"

[main.plugins.otg_mode_detector]
enabled = true
```

**Verify:** Config syntax is valid, pwnagotchi can load it

### Step 7: Integrate fix_services

```bash
# Backup original
sudo cp /path/to/fix_services.py /path/to/fix_services.py.bak

# Copy modified version
sudo cp pwnagotchi/plugins/default/fix_services.py /path/to/fix_services.py

# Test import
python3 -c "from pwnagotchi.plugins.default import fix_services; print('OK')"
```

**Verify:** Plugin imports, has OTG integration

### Step 8: Final Verification

```bash
# Run verification checklist
sudo bash deploy_step8.sh

# Or manually check:
- All scripts exist and are executable
- Systemd service is enabled
- Configuration files updated
- Plugins can be imported
- Log directory exists and is writable
```

## Troubleshooting

### Script not found errors
- Ensure you're in the repository directory
- Check file paths are correct
- Verify files were copied to Pi

### Permission errors
- Use `sudo` for all installation commands
- Check file permissions: `ls -l /usr/local/bin/detect_otg_mode.sh`

### Import errors
- Verify Python path: `python3 -c "import sys; print(sys.path)"`
- Check plugin directory location
- Ensure pwnagotchi is installed

### Service errors
- Check service status: `sudo systemctl status pwnagotchi-otg-detection`
- View logs: `sudo journalctl -u pwnagotchi-otg-detection.service -n 50`
- Check script paths in service file

### GPIO errors
- Verify GPIO pin is available: `gpio readall`
- Check pin number in config matches hardware
- Ensure RPi.GPIO is installed: `pip3 list | grep RPi.GPIO`

## Rollback

If something goes wrong:

1. Stop the service: `sudo systemctl stop pwnagotchi-otg-detection.service`
2. Disable the service: `sudo systemctl disable pwnagotchi-otg-detection.service`
3. Restore backups:
   - Config: `sudo cp /etc/pwnagotchi/config.toml.bak /etc/pwnagotchi/config.toml`
   - Plugins: `sudo cp /path/to/plugin.py.bak /path/to/plugin.py`
4. Remove scripts: `sudo rm /usr/local/bin/detect_otg_mode.sh /usr/local/bin/configure_usb_mode.sh`

## Testing

After deployment:

1. **Test in gadget mode** (OTG connected to PC):
   - Check logs: `tail -f /var/log/pwnagotchi/otg_*.log`
   - Verify mode: `cat /tmp/otg_mode` (should be "gadget")
   - Check USB interface: `ip addr show usb0`

2. **Test in host mode** (WiFi dongle in OTG adapter):
   - Check logs: `tail -f /var/log/pwnagotchi/otg_*.log`
   - Verify mode: `cat /tmp/otg_mode` (should be "host")
   - Check USB devices: `lsusb`
   - Check WiFi adapter: `ip link show`

## Support

Check logs for detailed information:
- `/var/log/pwnagotchi/otg_detection.log` - GPIO detection
- `/var/log/pwnagotchi/otg_config.log` - USB configuration
- `/var/log/pwnagotchi/otg_mode_detector.log` - Runtime plugin
- `journalctl -u pwnagotchi-otg-detection.service` - Service logs


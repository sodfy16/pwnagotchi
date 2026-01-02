# Quick Start - OTG Mode Detection Deployment

## Files Ready for Deployment

All deployment scripts and files are ready. Here's what you have:

### Deployment Scripts (run on Pi via SSH)
- `deploy_all.sh` - Runs all steps automatically
- `deploy_step1.sh` through `deploy_step8.sh` - Individual step scripts
- `DEPLOYMENT_GUIDE.md` - Detailed manual instructions

### Source Files (to be deployed)
- `scripts/detect_otg_mode.sh` - GPIO detection script
- `scripts/configure_usb_mode.sh` - USB mode configuration
- `scripts/pwnagotchi-otg-detection.service` - Systemd service
- `pwnagotchi/plugins/default/otg_mode_detector.py` - Python plugin
- `pwnagotchi/plugins/default/fix_services.py` - Modified with OTG integration

## Quick Deployment (via SSH Remote)

### Option 1: Automated (Recommended)

1. **Connect to Pi via SSH Remote extension in VS Code/Cursor**

2. **Copy all files to Pi** (if not already there via Remote SSH):
   ```bash
   # On your local machine
   scp -r /path/to/pwnagotchi pi@your-pi-ip:/home/pi/
   ```

3. **On the Pi, run the master script**:
   ```bash
   cd /home/pi/pwnagotchi
   sudo bash deploy_all.sh
   ```

### Option 2: Step-by-Step

Run each step individually for more control:

```bash
cd /path/to/pwnagotchi  # On Pi via SSH

sudo bash deploy_step1.sh  # Create log directory
sudo bash deploy_step2.sh  # Deploy detection script
sudo bash deploy_step3.sh  # Deploy config script
sudo bash deploy_step4.sh  # Install systemd service
sudo bash deploy_step5.sh  # Deploy Python plugin
sudo bash deploy_step6.sh  # Update configuration
sudo bash deploy_step7.sh  # Integrate fix_services
sudo bash deploy_step8.sh  # Final verification
```

## What Each Step Does

1. **Step 1**: Creates `/var/log/pwnagotchi/` directory
2. **Step 2**: Installs `detect_otg_mode.sh` and tests GPIO detection
3. **Step 3**: Installs `configure_usb_mode.sh` and tests USB configuration
4. **Step 4**: Installs systemd service and enables it
5. **Step 5**: Copies Python plugin to pwnagotchi plugins directory
6. **Step 6**: Updates `/etc/pwnagotchi/config.toml` with OTG settings
7. **Step 7**: Updates `fix_services.py` with OTG integration
8. **Step 8**: Verifies everything and offers to reboot

## Verification Commands

After deployment, verify with:

```bash
# Check scripts
ls -l /usr/local/bin/detect_otg_mode.sh
ls -l /usr/local/bin/configure_usb_mode.sh

# Check service
sudo systemctl status pwnagotchi-otg-detection.service

# Check logs
tail -f /var/log/pwnagotchi/otg_*.log

# Check detected mode
cat /tmp/otg_mode

# Test detection manually
sudo /usr/local/bin/detect_otg_mode.sh
echo $?  # 0 = gadget, 1 = host
```

## Troubleshooting

If a step fails:
1. Check the error message
2. Review the relevant log file
3. Fix the issue
4. Re-run that step's script

For detailed troubleshooting, see `DEPLOYMENT_GUIDE.md`.

## Next Steps After Deployment

1. **Reboot the Pi**: `sudo reboot`
2. **Monitor boot logs**: `journalctl -u pwnagotchi-otg-detection.service -f`
3. **Check detection**: `cat /tmp/otg_mode`
4. **View runtime logs**: `tail -f /var/log/pwnagotchi/otg_mode_detector.log`

## Hardware Setup

Remember to connect GPIO pin 5 (physical pin 29) to your OTG adapter's ground detection circuit:
- **HIGH (floating)** = Gadget mode (OTG connected to PC)
- **LOW (grounded)** = Host mode (WiFi dongle in OTG adapter)


# Repository Cleanup Summary

This document summarizes the cleanup performed to prepare the repository for deployment to a new Pi.

## Files Removed

The following temporary/debug deployment scripts were removed:
- `deploy_step1.sh` through `deploy_step8.sh` (consolidated into `scripts/install_otg_detection.sh`)
- `deploy_all.sh` (replaced by `deploy.sh`)
- `deploy_from_ssh_session.sh` (development script)
- `deploy_plugin_update.sh` (development script)
- `deploy_wifi_display.sh` (development script)
- `deploy_wifi_display_update.sh` (development script)
- `install_otg_detection.sh` (moved to `scripts/install_otg_detection.sh`)
- `transfer_to_pi.sh` (functionality merged into `deploy.sh`)
- `install_custom_plugins.sh` (user-specific, not part of main repo)

## Files Created/Updated

### New Files
- `deploy.sh` - Master deployment script for transferring files to Pi
- `scripts/install_otg_detection.sh` - Complete installation script (runs on Pi)
- `INSTALL.md` - Quick installation guide
- `.gitignore` - Git ignore rules for Python/build artifacts

### Updated Files
- `DEPLOYMENT_GUIDE.md` - Updated to reference new installation process
- `README.md` - Updated installation section

## Repository Structure

```
pwnagotchi/
├── deploy.sh                    # Transfer files to Pi
├── INSTALL.md                   # Quick installation guide
├── DEPLOYMENT_GUIDE.md          # Detailed deployment guide
├── README.md                    # Main readme with OTG feature docs
├── scripts/
│   ├── install_otg_detection.sh # Main installation script
│   ├── detect_otg_mode.sh       # GPIO detection script
│   ├── configure_usb_mode.sh   # USB mode configuration
│   ├── pwnagotchi-otg-detection.service  # Systemd service
│   └── ...                      # Other utility scripts
└── pwnagotchi/
    └── plugins/
        └── default/
            └── otg_mode_detector.py  # Python plugin
```

## Deployment Process

1. **From local machine**: Run `./deploy.sh` to transfer files
2. **On Pi**: Run `sudo bash scripts/install_otg_detection.sh` to install

That's it! The installation script handles everything automatically.


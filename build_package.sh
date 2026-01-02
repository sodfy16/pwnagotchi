#!/bin/bash
# Build script for Pwnagotchi with OTG Mode Detection
# Creates a distributable source package for flashing to the Pi

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${SCRIPT_DIR}/build"
PACKAGE_NAME="pwnagotchi-otg"
VERSION=$(python3 -c "import sys; sys.path.insert(0, '${SCRIPT_DIR}'); import pwnagotchi; print(pwnagotchi.__version__)" 2>/dev/null || echo "dev")
PACKAGE_DIR="${BUILD_DIR}/${PACKAGE_NAME}-${VERSION}"

echo "Building Pwnagotchi source package with OTG Mode Detection..."
echo "Version: ${VERSION}"

# Clean build directory
rm -rf "${BUILD_DIR}"
mkdir -p "${PACKAGE_DIR}"

# Copy source files
echo "Copying source files..."
cp -r "${SCRIPT_DIR}/pwnagotchi" "${PACKAGE_DIR}/"
cp "${SCRIPT_DIR}/pyproject.toml" "${PACKAGE_DIR}/" 2>/dev/null || true
cp "${SCRIPT_DIR}/MANIFEST.in" "${PACKAGE_DIR}/" 2>/dev/null || true
cp "${SCRIPT_DIR}/README.md" "${PACKAGE_DIR}/"
cp "${SCRIPT_DIR}/LICENSE.md" "${PACKAGE_DIR}/" 2>/dev/null || cp "${SCRIPT_DIR}/LICENSE" "${PACKAGE_DIR}/" 2>/dev/null || true

# Copy installation files
echo "Preparing installation scripts..."
mkdir -p "${PACKAGE_DIR}/scripts"
cp "${SCRIPT_DIR}/scripts/detect_otg_mode.sh" "${PACKAGE_DIR}/scripts/"
cp "${SCRIPT_DIR}/scripts/configure_usb_mode.sh" "${PACKAGE_DIR}/scripts/"
cp "${SCRIPT_DIR}/scripts/pwnagotchi-otg-detection.service" "${PACKAGE_DIR}/scripts/"
cp "${SCRIPT_DIR}/install_otg_detection.sh" "${PACKAGE_DIR}/"

# Create main installation script
cat > "${PACKAGE_DIR}/install.sh" << 'INSTALL_EOF'
#!/bin/bash
# Complete installation script for Pwnagotchi with OTG Mode Detection

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=========================================="
echo "Pwnagotchi with OTG Mode Detection"
echo "Installation Script"
echo "=========================================="
echo ""

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
    echo "Please run as root (use sudo)"
    exit 1
fi

# Check Python version
PYTHON_CMD="python3"
if ! command -v python3 &> /dev/null; then
    echo "Error: python3 not found"
    exit 1
fi

# Check if virtual environment exists
VENV_PATH="/home/pi/.pwn"
if [ -d "${VENV_PATH}" ]; then
    echo "Using existing virtual environment at ${VENV_PATH}..."
    source "${VENV_PATH}/bin/activate"
    PIP_CMD="pip"
else
    echo "Installing system-wide..."
    PIP_CMD="pip3"
fi

# Install Python package from source
echo ""
echo "Step 1: Installing Python package from source..."
cd "${SCRIPT_DIR}"

# Install dependencies if needed
echo "Installing/updating dependencies..."
${PIP_CMD} install --upgrade setuptools wheel 2>/dev/null || true

# Install the package
${PIP_CMD} install -e . || ${PIP_CMD} install . || {
    echo "Installing manually..."
    PYTHONPATH="${SCRIPT_DIR}:${PYTHONPATH}" ${PIP_CMD} install -e "${SCRIPT_DIR}" || {
        echo "Copying files manually..."
        INSTALL_DIR=$(python3 -c "import site; print(site.getsitepackages()[0])" 2>/dev/null || echo "/usr/local/lib/python3.11/dist-packages")
        mkdir -p "${INSTALL_DIR}/pwnagotchi"
        cp -r "${SCRIPT_DIR}/pwnagotchi"/* "${INSTALL_DIR}/pwnagotchi/"
    }
}

# Install OTG detection system
echo ""
echo "Step 2: Installing OTG detection system..."
bash "${SCRIPT_DIR}/install_otg_detection.sh"

echo ""
echo "=========================================="
echo "Installation complete!"
echo "=========================================="
echo ""
echo "Next steps:"
echo "1. Configure OTG detection in /etc/pwnagotchi/config.toml if needed"
echo "2. Reboot the Pi to activate OTG detection"
echo "3. Check logs at /var/log/pwnagotchi/otg_*.log"
echo ""
INSTALL_EOF

chmod +x "${PACKAGE_DIR}/install.sh"
chmod +x "${PACKAGE_DIR}/install_otg_detection.sh"
chmod +x "${PACKAGE_DIR}/scripts/detect_otg_mode.sh"
chmod +x "${PACKAGE_DIR}/scripts/configure_usb_mode.sh"

# Create README
cat > "${PACKAGE_DIR}/README_INSTALL.txt" << 'README_EOF'
Pwnagotchi with OTG Mode Detection - Installation Package
========================================================

This package includes Pwnagotchi with automatic OTG (On-The-Go) mode detection
that allows switching between USB gadget mode (PC connectivity) and USB host
mode (external WiFi dongles).

INSTALLATION
------------

1. Copy this entire directory to your Raspberry Pi

2. Run the installation script as root:
   sudo bash install.sh

   This will:
   - Install the Pwnagotchi Python package from source
   - Install OTG detection scripts to /usr/local/bin
   - Install and enable the systemd service

3. Reboot the Pi:
   sudo reboot

CONFIGURATION
-------------

The OTG detection is configured in /etc/pwnagotchi/config.toml:

[main.otg_detection]
enabled = true
gpio_pin = 5  # GPIO pin for detection (BCM numbering)
detection_delay = 2  # Seconds to wait after boot

[main.plugins.otg_mode_detector]
enabled = true

HARDWARE SETUP
--------------

Connect a GPIO pin (default: GPIO 5, physical pin 29) to the OTG adapter's
ground pin detection circuit:
- When OTG adapter is connected to PC: GPIO reads HIGH (floating)
- When WiFi dongle is in OTG adapter: GPIO reads LOW (grounded)

VERIFICATION
------------

After installation and reboot, check:
- Service status: sudo systemctl status pwnagotchi-otg-detection
- Logs: tail -f /var/log/pwnagotchi/otg_*.log
- Current mode: cat /tmp/otg_mode

TROUBLESHOOTING
---------------

See the main README.md for detailed troubleshooting information.

All logs are written to /var/log/pwnagotchi/:
- otg_detection.log - GPIO detection results
- otg_config.log - USB mode configuration
- otg_mode_detector.log - Runtime plugin activity
README_EOF

# Create tarball
echo "Creating distribution package..."
cd "${BUILD_DIR}"
tar -czf "${PACKAGE_NAME}-${VERSION}.tar.gz" "${PACKAGE_NAME}-${VERSION}"

# Also create a zip file
cd "${BUILD_DIR}"
zip -r "${PACKAGE_NAME}-${VERSION}.zip" "${PACKAGE_NAME}-${VERSION}" >/dev/null 2>&1 || {
    echo "Note: zip command not available, only tar.gz created"
}

echo ""
echo "=========================================="
echo "Package built successfully!"
echo "=========================================="
echo ""
echo "Package location:"
echo "  ${BUILD_DIR}/${PACKAGE_NAME}-${VERSION}.tar.gz"
if [ -f "${BUILD_DIR}/${PACKAGE_NAME}-${VERSION}.zip" ]; then
    echo "  ${BUILD_DIR}/${PACKAGE_NAME}-${VERSION}.zip"
fi
echo ""
echo "To install on Pi:"
echo "1. Copy the .tar.gz file to your Pi"
echo "2. Extract: tar -xzf ${PACKAGE_NAME}-${VERSION}.tar.gz"
echo "3. Install: cd ${PACKAGE_NAME}-${VERSION} && sudo bash install.sh"
echo "4. Reboot: sudo reboot"
echo ""

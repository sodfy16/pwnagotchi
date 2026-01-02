#!/bin/bash
# Master deployment script for OTG Mode Detection feature
# This script deploys all OTG detection components to a fresh Pwnagotchi installation

set -e

PI_USER="${PI_USER:-pi}"
PI_HOST="${PI_HOST:-10.0.0.2}"
PI_PATH="${PI_PATH:-/home/pi/pwnagotchi}"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo "=========================================="
echo "Pwnagotchi OTG Mode Detection Deployment"
echo "=========================================="
echo ""
echo "Target: ${PI_USER}@${PI_HOST}:${PI_PATH}"
echo ""

# Check connectivity
echo -n "Testing connection... "
if ping -c 1 -W 2 "${PI_HOST}" >/dev/null 2>&1; then
    echo -e "${GREEN}✓${NC}"
else
    echo -e "${YELLOW}⚠${NC} Cannot ping ${PI_HOST}"
    echo "Continuing anyway..."
fi

# Create directory on Pi
echo "Creating directory on Pi..."
ssh "${PI_USER}@${PI_HOST}" "mkdir -p ${PI_PATH}"

# Transfer essential files
echo ""
echo "Transferring files..."
scp -r scripts/ "${PI_USER}@${PI_HOST}:${PI_PATH}/"
scp pwnagotchi/plugins/default/otg_mode_detector.py "${PI_USER}@${PI_HOST}:${PI_PATH}/"
scp pwnagotchi/plugins/default/fix_services.py "${PI_USER}@${PI_HOST}:${PI_PATH}/" 2>/dev/null || echo "fix_services.py not found (optional)"

# Make scripts executable
echo "Setting permissions..."
ssh "${PI_USER}@${PI_HOST}" "chmod +x ${PI_PATH}/scripts/*.sh"

echo ""
echo -e "${GREEN}Transfer complete!${NC}"
echo ""
echo "Next steps on the Pi:"
echo "  ssh ${PI_USER}@${PI_HOST}"
echo "  cd ${PI_PATH}"
echo "  sudo bash scripts/install_otg_detection.sh"
echo ""


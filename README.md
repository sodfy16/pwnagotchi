# Pwnagotchi
This is the main source for all forks:
- RPiZeroW (32bit)
- RPiZero2W, RPi3, RPi4, RPi5 (64bit)

**For installation docs check out the [wiki](https://github.com/jayofelony/pwnagotchi/wiki)!**

If you want to sponsor this project you can use GH Sponsor or cryptocurrency:

[GH Sponsor](https://github.com/sponsors/jayofelony)

Or send some ethereum: 0x33ceC4Abe80fDE460a924d596d4dE31Bc0767bb6

**Proudly partnering with [PiSugar](https://www.pisugar.com)!!**

---

[Pwnagotchi](https://pwnagotchi.org/) is a Raspberry Pi leveraging [bettercap](https://www.bettercap.org/) that survives from its surrounding Wi-Fi environment to maximize the crackable WPA key material it captures (either passively, or by performing authentication and association attacks). This material is collected as PCAP files containing any form of handshake supported by [hashcat](https://hashcat.net/hashcat/), including [PMKIDs](https://www.evilsocket.net/2019/02/13/Pwning-WiFi-networks-with-bettercap-and-the-PMKID-client-less-attack/), 
full and half WPA handshakes.

![ui](https://i.imgur.com/X68GXrn.png)

The "old" Pwnagotchi used to have AI to help it learn from its environment, but since then AI seemed to destabilize the Wi-Fi firmware. So I have chosen to remove the AI completely to give the Pwnagotchi more up-time and longer battery life when taking it on a walk.

Multiple units within close physical proximity can "talk" to each other, advertising their presence to each other by broadcasting custom information elements using a parasite protocol I've built on top of the existing dot11 standard.

## OTG Mode Detection

This fork includes automatic OTG (On-The-Go) mode detection that allows the Pwnagotchi to switch between USB gadget mode (for PC connectivity) and USB host mode (for external WiFi dongles) based on the OTG adapter's ground pin state.

### How It Works

The system detects the USB operation mode by monitoring a GPIO pin connected to the OTG adapter's ground pin:
- **HIGH (floating)**: When the OTG adapter is connected to a PC, the ground pin floats, resulting in gadget mode
- **LOW (grounded)**: When a WiFi dongle is plugged into the OTG adapter, the ground pin is grounded, resulting in host mode

### Configuration

The OTG detection can be configured in `/etc/pwnagotchi/config.toml`:

```toml
[main.otg_detection]
enabled = true
gpio_pin = 5  # GPIO pin for detection (BCM numbering, default: GPIO 5)
detection_delay = 2  # Seconds to wait after boot for stable detection
log_level = "INFO"  # DEBUG, INFO, WARNING, ERROR

[main.plugins.otg_mode_detector]
enabled = true
```

### Logging and Troubleshooting

All OTG-related operations are logged to `/var/log/pwnagotchi/`:
- `otg_detection.log` - GPIO pin detection results
- `otg_config.log` - USB mode configuration operations
- `otg_mode_detector.log` - Runtime plugin activity

To view logs:
```bash
tail -f /var/log/pwnagotchi/otg_*.log
```

To check current mode:
```bash
cat /tmp/otg_mode
```

To check systemd service status:
```bash
systemctl status pwnagotchi-otg-detection
```

### Installation

See `INSTALL.md` for installation instructions. The installation process includes:
- GPIO detection script
- USB mode configuration script
- Systemd service for boot-time detection
- Python plugin for runtime monitoring and WiFi display

Quick install:
```bash
./deploy.sh  # From local machine
# Then on Pi:
sudo bash scripts/install_otg_detection.sh
```

## Documentation

https://github.com/jayofelony/pwnagotchi/wiki 
https://pwnagotchi.org

## Links

| &nbsp;    | Official Links                                           |
|-----------|----------------------------------------------------------|
| Website   | [pwnagotchi.org](https://pwnagotchi.org/)                  |
| Chat      | [discord](https://discord.gg/PGgnzFbz4M) |
| Subreddit | [r/pwnagotchi](https://www.reddit.com/r/pwnagotchi/)     |

## License

`pwnagotchi` created by [@evilsocket](https://x.com/evilsocket) and updated by [us](https://github.com/jayofelony/pwnagotchi/graphs/contributors). It is released under the GPL3 license.

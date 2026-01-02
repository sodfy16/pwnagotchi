import logging
import os
import subprocess
import time
import threading
import RPi.GPIO as GPIO

import pwnagotchi
import pwnagotchi.plugins as plugins
from pwnagotchi.ui.components import LabeledValue, Text
from pwnagotchi.ui.view import BLACK
import pwnagotchi.ui.fonts as fonts


class OTGModeDetector(plugins.Plugin):
    __author__ = 'pwnagotchi'
    __version__ = '1.0.0'
    __license__ = 'GPL3'
    __description__ = 'Detects and monitors OTG mode (USB gadget vs host) using GPIO pin detection'
    __name__ = 'OTG_Mode_Detector'
    __help__ = """
    Automatically detects USB operation mode using OTG adapter ground pin state.
    HIGH (floating) = Gadget mode (PC connected via OTG)
    LOW (grounded) = Host mode (WiFi dongle in OTG adapter)
    Provides runtime monitoring and status information.
    """

    def __init__(self):
        self.options = dict()
        self.gpio_pin = 5  # Default GPIO 5
        self.detection_delay = 2
        self.log_level = "INFO"
        self.log_file = "/var/log/pwnagotchi/otg_mode_detector.log"
        self.mode_file = "/tmp/otg_mode"
        self.current_mode = None
        self.last_gpio_state = None
        self.monitoring = False
        self.monitor_thread = None
        self.logger = None
        # WiFi display configuration
        self.wifi_display_enabled = True
        self.wifi_display_format = "compact"
        self.wifi_display_position = None
        self.wifi_display_show_driver = False
        self.pwnagotchi_config = None
        self._setup_logging()

    def _setup_logging(self):
        """Setup file logging for the plugin"""
        self.logger = None
        try:
            # Create log directory if it doesn't exist
            log_dir = os.path.dirname(self.log_file)
            if not os.path.exists(log_dir):
                try:
                    os.makedirs(log_dir, exist_ok=True)
                except (PermissionError, OSError) as e:
                    # Log directory creation may fail during import test
                    # Will be retried when plugin is actually loaded by pwnagotchi
                    logging.debug(f"[OTG_Mode_Detector] Could not create log directory (will retry later): {e}")
                    return

            # Setup file handler
            import logging.handlers
            file_handler = logging.handlers.RotatingFileHandler(
                self.log_file,
                maxBytes=10485760,  # 10MB
                backupCount=5
            )
            file_handler.setLevel(getattr(logging, self.log_level.upper(), logging.INFO))
            formatter = logging.Formatter(
                '[%(asctime)s] [%(levelname)s] [OTG_Mode_Detector] %(message)s',
                datefmt='%Y-%m-%d %H:%M:%S'
            )
            file_handler.setFormatter(formatter)
            
            self.logger = logging.getLogger('otg_mode_detector')
            self.logger.addHandler(file_handler)
            self.logger.setLevel(getattr(logging, self.log_level.upper(), logging.INFO))
        except (PermissionError, OSError) as e:
            # File logging may fail during import test - this is OK
            # Will work when pwnagotchi loads the plugin as root
            logging.debug(f"[OTG_Mode_Detector] Could not setup file logging (will retry later): {e}")
            self.logger = None

    def _log(self, level, message):
        """Log message to both main logger and file logger"""
        log_func = getattr(logging, level.lower(), logging.info)
        log_func(f"[OTG_Mode_Detector] {message}")
        if self.logger:
            log_func = getattr(self.logger, level.lower(), self.logger.info)
            log_func(message)

    def _read_gpio(self):
        """Read GPIO pin state"""
        try:
            GPIO.setmode(GPIO.BCM)
            GPIO.setup(self.gpio_pin, GPIO.IN, pull_up_down=GPIO.PUD_UP)
            time.sleep(0.1)  # Brief delay for stable reading
            value = GPIO.input(self.gpio_pin)
            return value
        except Exception as e:
            self._log("error", f"Failed to read GPIO {self.gpio_pin}: {e}")
            return None

    def _detect_mode(self):
        """Detect current OTG mode from GPIO pin"""
        gpio_value = self._read_gpio()
        
        if gpio_value is None:
            return None
        
        if gpio_value == GPIO.HIGH or gpio_value == 1:
            mode = "gadget"
            state = "HIGH"
        elif gpio_value == GPIO.LOW or gpio_value == 0:
            mode = "host"
            state = "LOW"
        else:
            self._log("warning", f"Unexpected GPIO value: {gpio_value}")
            return None

        # Log state change if detected
        if self.last_gpio_state is not None and self.last_gpio_state != gpio_value:
            self._log("info", f"GPIO state changed: {self.last_gpio_state} -> {gpio_value} ({state})")
            self._log("info", f"Mode changed: {self.current_mode} -> {mode}")

        self.last_gpio_state = gpio_value
        return mode

    def _write_mode_file(self, mode):
        """Write detected mode to file"""
        try:
            with open(self.mode_file, 'w') as f:
                f.write(mode)
            self._log("debug", f"Mode written to {self.mode_file}: {mode}")
        except Exception as e:
            self._log("error", f"Failed to write mode file: {e}")

    def _log_wifi_interfaces(self):
        """Log information about available WiFi interfaces"""
        try:
            import subprocess
            # Get all network interfaces
            result = subprocess.run(['ip', 'link', 'show'], capture_output=True, text=True, timeout=5)
            interfaces = []
            for line in result.stdout.split('\n'):
                if 'wlan' in line.lower() or 'wlx' in line.lower() or 'wlp' in line.lower():
                    interfaces.append(line.strip())
            
            if interfaces:
                self._log("info", f"WiFi interfaces found: {len(interfaces)}")
                for iface in interfaces:
                    self._log("info", f"  {iface}")
                    
                    # Check if USB device
                    ifname = iface.split(':')[1].strip().split()[0] if ':' in iface else ""
                    if ifname:
                        try:
                            subsystem_path = f"/sys/class/net/{ifname}/device/subsystem"
                            if os.path.exists(subsystem_path):
                                subsystem = os.readlink(subsystem_path)
                                if 'usb' in subsystem:
                                    self._log("info", f"    → USB WiFi adapter: {ifname}")
                                    # Get driver
                                    driver_path = f"/sys/class/net/{ifname}/device/driver"
                                    if os.path.exists(driver_path):
                                        driver = os.path.basename(os.readlink(driver_path))
                                        self._log("info", f"    → Driver: {driver}")
                        except Exception as e:
                            self._log("debug", f"Could not check USB status for {ifname}: {e}")
            else:
                self._log("info", "No WiFi interfaces found")
        except Exception as e:
            self._log("debug", f"Error logging WiFi interfaces: {e}")

    def _get_wifi_adapter_info(self):
        """
        Get information about the active WiFi adapter.
        Returns a dictionary with interface_name, mac_address, mac_short, driver, is_usb, is_onboard
        """
        info = {
            'interface_name': None,
            'mac_address': None,
            'mac_short': None,
            'driver': None,
            'is_usb': False,
            'is_onboard': False
        }
        
        try:
            # First, try to get the configured interface from pwnagotchi config
            configured_iface = None
            if self.pwnagotchi_config and 'main' in self.pwnagotchi_config:
                configured_iface = self.pwnagotchi_config['main'].get('iface', None)
                self._log("info", f"Configured interface from config: {configured_iface}")
            
            # If config has monitor mode interface (e.g., wlan0mon), try to find base interface
            base_iface = None
            if configured_iface and configured_iface.endswith('mon'):
                # Try to find the base interface (e.g., wlan0mon -> wlan0)
                base_iface = configured_iface[:-3]  # Remove 'mon' suffix
                self._log("debug", f"Monitor mode interface detected, trying base: {base_iface}")
            
            # Check if base interface exists in /sys/class/net/
            if base_iface and os.path.exists(f"/sys/class/net/{base_iface}"):
                configured_iface = base_iface
                self._log("debug", f"Using base interface: {configured_iface}")
            elif configured_iface and not os.path.exists(f"/sys/class/net/{configured_iface}"):
                # Config interface doesn't exist, try base
                if base_iface and os.path.exists(f"/sys/class/net/{base_iface}"):
                    configured_iface = base_iface
                else:
                    configured_iface = None  # Reset if it doesn't exist
                    self._log("debug", f"Configured interface doesn't exist, will auto-detect")
            
            # If no valid config interface, try to detect active interface
            if not configured_iface:
                # Check which WiFi interface is UP
                result = subprocess.run(['ip', 'link', 'show'], capture_output=True, text=True, timeout=5)
                for line in result.stdout.split('\n'):
                    if 'state UP' in line.lower():
                        # Extract interface name
                        parts = line.split(':')
                        if len(parts) >= 2:
                            ifname = parts[1].strip().split()[0]
                            if ifname.startswith(('wlan', 'wlx', 'wlp')):
                                configured_iface = ifname
                                self._log("debug", f"Found UP interface: {configured_iface}")
                                break
            
            # If still no interface, try to find any WiFi interface (including monitor mode)
            if not configured_iface:
                result = subprocess.run(['ip', 'link', 'show'], capture_output=True, text=True, timeout=5)
                for line in result.stdout.split('\n'):
                    if ':' in line:
                        parts = line.split(':')
                        if len(parts) >= 2:
                            ifname = parts[1].strip().split()[0]
                            if ifname.startswith(('wlan', 'wlx', 'wlp')):
                                # Try base interface first
                                if ifname.endswith('mon'):
                                    base = ifname[:-3]
                                    if os.path.exists(f"/sys/class/net/{base}"):
                                        configured_iface = base
                                    else:
                                        configured_iface = ifname
                                else:
                                    configured_iface = ifname
                                self._log("debug", f"Found any WiFi interface: {configured_iface}")
                                break
            
            # Last resort: check /sys/class/net/ directly
            if not configured_iface:
                try:
                    for ifname in os.listdir('/sys/class/net/'):
                        if ifname.startswith(('wlan', 'wlx', 'wlp')) and not ifname.endswith('mon'):
                            configured_iface = ifname
                            self._log("debug", f"Found interface from /sys/class/net/: {configured_iface}")
                            break
                except Exception as e:
                    self._log("debug", f"Error listing /sys/class/net/: {e}")
            
            if not configured_iface:
                self._log("info", "No WiFi interface found")
                return info
            
            self._log("info", f"Configured interface: {configured_iface}")
            
            # Now check ALL WiFi interfaces to find USB ones
            # Priority: USB interfaces > configured interface > any other interface
            all_interfaces = []
            usb_interfaces = []
            
            try:
                # Get all WiFi interfaces from /sys/class/net/
                for ifname in os.listdir('/sys/class/net/'):
                    if ifname.startswith(('wlan', 'wlx', 'wlp')) and not ifname.endswith('mon'):
                        interface_path = f"/sys/class/net/{ifname}"
                        is_usb = False
                        
                        # Check if USB device
                        subsystem_path = f"{interface_path}/device/subsystem"
                        if os.path.exists(subsystem_path):
                            try:
                                subsystem = os.readlink(subsystem_path)
                                if 'usb' in subsystem:
                                    is_usb = True
                                    usb_interfaces.append(ifname)
                                    self._log("info", f"Found USB WiFi interface: {ifname}")
                            except Exception:
                                pass
                        
                        all_interfaces.append((ifname, is_usb))
            except Exception as e:
                self._log("debug", f"Error scanning interfaces: {e}")
            
            # Choose interface: prefer USB, then configured, then any
            selected_iface = None
            if usb_interfaces:
                # Use first USB interface found
                selected_iface = usb_interfaces[0]
                self._log("info", f"Using USB interface: {selected_iface}")
            elif configured_iface:
                # Use configured interface
                selected_iface = configured_iface
                self._log("info", f"Using configured interface: {selected_iface}")
            elif all_interfaces:
                # Use first available interface
                selected_iface = all_interfaces[0][0]
                self._log("info", f"Using first available interface: {selected_iface}")
            
            if not selected_iface:
                self._log("info", "No WiFi interface found")
                return info
            
            info['interface_name'] = selected_iface
            
            # Get MAC address
            mac_path = f"/sys/class/net/{selected_iface}/address"
            if os.path.exists(mac_path):
                try:
                    with open(mac_path, 'r') as f:
                        mac = f.read().strip()
                        info['mac_address'] = mac
                        # Get last 4 characters (last 2 bytes) for short display
                        if mac:
                            parts = mac.split(':')
                            if len(parts) >= 2:
                                info['mac_short'] = ':'.join(parts[-2:])
                except Exception as e:
                    self._log("debug", f"Failed to read MAC address: {e}")
            
            # Check if USB device (re-check for selected interface)
            subsystem_path = f"/sys/class/net/{selected_iface}/device/subsystem"
            if os.path.exists(subsystem_path):
                try:
                    subsystem = os.readlink(subsystem_path)
                    if 'usb' in subsystem:
                        info['is_usb'] = True
                        self._log("info", f"Interface {selected_iface} is USB")
                    else:
                        info['is_onboard'] = True
                        self._log("info", f"Interface {selected_iface} is onboard")
                except Exception as e:
                    self._log("debug", f"Could not check subsystem: {e}")
                    # Default to onboard if check fails
                    info['is_onboard'] = True
            else:
                # If no device subsystem, assume onboard (e.g., brcmfmac)
                info['is_onboard'] = True
                self._log("info", f"Interface {selected_iface} has no device subsystem, assuming onboard")
            
            # Get driver
            driver_path = f"/sys/class/net/{selected_iface}/device/driver"
            if os.path.exists(driver_path):
                try:
                    driver = os.path.basename(os.readlink(driver_path))
                    info['driver'] = driver
                    self._log("info", f"Interface {selected_iface} driver: {driver}")
                except Exception as e:
                    self._log("debug", f"Could not read driver: {e}")
            
        except Exception as e:
            self._log("debug", f"Error getting WiFi adapter info: {e}")
        
        return info

    def _monitor_mode(self):
        """Background thread to monitor GPIO state changes"""
        self._log("info", "Starting mode monitoring thread")
        while self.monitoring:
            try:
                detected_mode = self._detect_mode()
                if detected_mode and detected_mode != self.current_mode:
                    old_mode = self.current_mode
                    self.current_mode = detected_mode
                    self._write_mode_file(detected_mode)
                    self._log("info", f"Mode switch detected: {old_mode} -> {detected_mode}")
                    # Log WiFi interfaces when mode changes
                    if detected_mode == "host":
                        self._log("info", "Host mode detected - checking for USB WiFi adapters...")
                        self._log_wifi_interfaces()
                    # Could trigger mode reconfiguration here if needed
                elif detected_mode:
                    self.current_mode = detected_mode
                
                time.sleep(5)  # Check every 5 seconds
            except Exception as e:
                self._log("error", f"Error in monitoring thread: {e}")
                time.sleep(10)  # Wait longer on error

    def _log_wifi_diagnostic(self):
        """Log comprehensive WiFi interface diagnostic information"""
        try:
            diag_log = "/var/log/pwnagotchi/wifi_usage.log"
            timestamp = time.strftime("%Y-%m-%d %H:%M:%S")
            
            with open(diag_log, 'a') as f:
                f.write(f"\n[{timestamp}] Plugin WiFi Diagnostic\n")
                f.write("=" * 50 + "\n")
                
                # Check configured interface
                if self.pwnagotchi_config and 'main' in self.pwnagotchi_config:
                    config_iface = self.pwnagotchi_config['main'].get('iface', 'not set')
                    f.write(f"Configured interface: {config_iface}\n")
                
                # Check bettercap process and what interface it's using
                try:
                    result = subprocess.run(['pgrep', '-f', 'bettercap'], capture_output=True, text=True, timeout=2)
                    if result.returncode == 0:
                        pid = result.stdout.strip().split('\n')[0]
                        f.write(f"Bettercap PID: {pid}\n")
                        
                        # Get full command line
                        try:
                            with open(f"/proc/{pid}/cmdline", 'r') as cmdline_file:
                                cmdline = cmdline_file.read().replace('\0', ' ')
                                f.write(f"Bettercap command: {cmdline}\n")
                                # Extract interface from command
                                if '-I' in cmdline:
                                    parts = cmdline.split()
                                    for i, part in enumerate(parts):
                                        if part == '-I' and i + 1 < len(parts):
                                            f.write(f"Bettercap interface: {parts[i+1]}\n")
                                            break
                        except Exception as e:
                            f.write(f"Could not read cmdline: {e}\n")
                        
                        # Check what network interfaces the process has open
                        try:
                            result3 = subprocess.run(['lsof', '-p', pid], capture_output=True, text=True, timeout=2)
                            if result3.returncode == 0:
                                for line in result3.stdout.split('\n'):
                                    if 'wlan' in line.lower() or 'wlx' in line.lower() or 'wlp' in line.lower():
                                        f.write(f"Bettercap open file: {line}\n")
                        except:
                            pass
                    else:
                        f.write("Bettercap not running\n")
                except Exception as e:
                    f.write(f"Error checking bettercap: {e}\n")
                
                # Check USB devices via lsusb
                f.write("\nUSB Devices (lsusb):\n")
                try:
                    result = subprocess.run(['lsusb'], capture_output=True, text=True, timeout=2)
                    if result.returncode == 0:
                        for line in result.stdout.split('\n'):
                            if any(keyword in line.lower() for keyword in ['network', 'wireless', 'wifi', '802.11', 'ralink', 'realtek', 'atheros', 'broadcom']):
                                f.write(f"  {line}\n")
                        if not any('network' in line.lower() or 'wireless' in line.lower() for line in result.stdout.split('\n')):
                            f.write("  (No obvious WiFi adapters in lsusb output)\n")
                except Exception as e:
                    f.write(f"  Error running lsusb: {e}\n")
                
                # Check dmesg for USB WiFi devices
                f.write("\nRecent USB/WiFi dmesg:\n")
                try:
                    result = subprocess.run(['dmesg'], capture_output=True, text=True, timeout=2)
                    if result.returncode == 0:
                        lines = result.stdout.split('\n')
                        # Get last 50 lines and filter for USB/WiFi
                        for line in lines[-50:]:
                            if any(keyword in line.lower() for keyword in ['usb', 'wlan', 'wireless', '802.11']):
                                f.write(f"  {line}\n")
                except Exception as e:
                    f.write(f"  Error checking dmesg: {e}\n")
                
                # List ALL network interfaces first
                f.write("\nAll network interfaces in /sys/class/net/:\n")
                try:
                    all_net_ifaces = os.listdir('/sys/class/net/')
                    for ifname in sorted(all_net_ifaces):
                        f.write(f"  {ifname}\n")
                except Exception as e:
                    f.write(f"  Error listing: {e}\n")
                
                # List WiFi interfaces with details
                f.write("\nWiFi interfaces (detailed):\n")
                for ifname in os.listdir('/sys/class/net/'):
                    if ifname.startswith(('wlan', 'wlx', 'wlp')):
                        f.write(f"  {ifname}:\n")
                        
                        # State
                        try:
                            with open(f"/sys/class/net/{ifname}/operstate", 'r') as state_file:
                                state = state_file.read().strip()
                                f.write(f"    State: {state}\n")
                        except:
                            pass
                        
                        # MAC
                        try:
                            with open(f"/sys/class/net/{ifname}/address", 'r') as mac_file:
                                mac = mac_file.read().strip()
                                f.write(f"    MAC: {mac}\n")
                        except:
                            pass
                        
                        # USB check
                        subsystem_path = f"/sys/class/net/{ifname}/device/subsystem"
                        if os.path.exists(subsystem_path):
                            try:
                                subsystem = os.readlink(subsystem_path)
                                if 'usb' in subsystem:
                                    f.write(f"    Type: USB\n")
                                    # Get vendor/product
                                    try:
                                        with open(f"/sys/class/net/{ifname}/device/idVendor", 'r') as v:
                                            vendor = v.read().strip()
                                        with open(f"/sys/class/net/{ifname}/device/idProduct", 'r') as p:
                                            product = p.read().strip()
                                        f.write(f"    USB ID: {vendor}:{product}\n")
                                    except:
                                        pass
                                else:
                                    f.write(f"    Type: Onboard\n")
                            except:
                                pass
                        else:
                            f.write(f"    Type: Onboard (no device)\n")
                        
                        # Driver
                        driver_path = f"/sys/class/net/{ifname}/device/driver"
                        if os.path.exists(driver_path):
                            try:
                                driver = os.path.basename(os.readlink(driver_path))
                                f.write(f"    Driver: {driver}\n")
                            except:
                                pass
                
                f.write("=" * 50 + "\n")
        except Exception as e:
            self._log("error", f"Failed to write diagnostic log: {e}")

    def on_loaded(self):
        """Called when plugin is loaded"""
        # Retry logging setup if it failed during __init__ (e.g., permission issues during import test)
        if self.logger is None:
            self._setup_logging()
        
        # Log diagnostic information
        self._log_wifi_diagnostic()
        
        # Load configuration
        if 'gpio_pin' in self.options:
            self.gpio_pin = int(self.options['gpio_pin'])
        if 'detection_delay' in self.options:
            self.detection_delay = float(self.options['detection_delay'])
        if 'log_level' in self.options:
            self.log_level = self.options['log_level']
        if 'log_file' in self.options:
            self.log_file = self.options['log_file']
            self._setup_logging()
        
        # Load WiFi display configuration
        if 'wifi_display_enabled' in self.options:
            self.wifi_display_enabled = self.options['wifi_display_enabled'] in (True, 'true', 'True', '1', 1)
        if 'wifi_display_format' in self.options:
            self.wifi_display_format = self.options['wifi_display_format']
        if 'wifi_display_position' in self.options:
            try:
                pos = self.options['wifi_display_position'].split(',')
                self.wifi_display_position = (int(pos[0].strip()), int(pos[1].strip()))
            except Exception:
                self.wifi_display_position = None
        if 'wifi_display_show_driver' in self.options:
            self.wifi_display_show_driver = self.options['wifi_display_show_driver'] in (True, 'true', 'True', '1', 1)

        self._log("info", f"Plugin loaded (GPIO pin: {self.gpio_pin})")

        # Initial mode detection
        time.sleep(self.detection_delay)
        detected_mode = self._detect_mode()
        if detected_mode:
            self.current_mode = detected_mode
            self._write_mode_file(detected_mode)
            self._log("info", f"Initial mode detection: {detected_mode}")
            
            # Log WiFi interfaces based on detected mode
            if detected_mode == "host":
                self._log("info", "Host mode detected - logging WiFi interface information...")
                self._log_wifi_interfaces()
        else:
            # Try reading from mode file if detection failed
            try:
                if os.path.exists(self.mode_file):
                    with open(self.mode_file, 'r') as f:
                        self.current_mode = f.read().strip()
                    self._log("info", f"Mode read from file: {self.current_mode}")
                    if self.current_mode == "host":
                        self._log_wifi_interfaces()
            except Exception as e:
                self._log("warning", f"Failed to read mode from file: {e}")

        # Start monitoring thread
        self.monitoring = True
        self.monitor_thread = threading.Thread(target=self._monitor_mode, daemon=True)
        self.monitor_thread.start()

    def on_unload(self, ui):
        """Called when plugin is unloaded"""
        self._log("info", "Plugin unloading, stopping monitoring")
        self.monitoring = False
        if self.monitor_thread:
            self.monitor_thread.join(timeout=5)
        try:
            GPIO.cleanup()
        except Exception:
            pass
        # Remove UI element if it exists
        if self.wifi_display_enabled:
            try:
                with ui._lock:
                    ui.remove_element('wifi_adapter')
            except Exception:
                pass

    def on_config_changed(self, config):
        """Called when pwnagotchi config changes"""
        self.pwnagotchi_config = config

    def _get_display_position(self, ui):
        """Determine the position for WiFi adapter display based on display type"""
        if self.wifi_display_position:
            return self.wifi_display_position
        
        # Auto-detect position based on display type
        # Position in bottom-left area, avoiding existing elements
        if ui.is_waveshare_v2():
            return (0, 84)  # Bottom-left
        elif ui.is_waveshare_v1():
            return (0, 80)  # Bottom-left
        elif ui.is_waveshare144lcd():
            return (0, 77)  # Bottom-left
        elif ui.is_inky():
            return (0, 68)  # Bottom-left
        elif ui.is_waveshare2in7():
            return (0, 138)  # Bottom-left
        elif ui.is_waveshare1in54V2():
            return (0, 77)  # Bottom-left
        else:
            # Default position for unknown displays
            return (0, int(ui.height() * 0.7))

    def on_ui_setup(self, ui):
        """Setup UI elements"""
        if not self.wifi_display_enabled:
            return
        
        try:
            position = self._get_display_position(ui)
            
            # Use LabeledValue for compact format, Text for detailed format
            if self.wifi_display_format == "detailed":
                ui.add_element(
                    'wifi_adapter',
                    Text(
                        color=BLACK,
                        value='WIFI: -',
                        position=position,
                        font=fonts.Small
                    )
                )
            else:
                ui.add_element(
                    'wifi_adapter',
                    LabeledValue(
                        color=BLACK,
                        label='WIFI',
                        value='-',
                        position=position,
                        label_font=fonts.BoldSmall,
                        text_font=fonts.Small,
                        label_spacing=2
                    )
                )
            self._log("info", f"WiFi adapter UI element added at position {position} (format: {self.wifi_display_format})")
        except Exception as e:
            self._log("error", f"Failed to setup WiFi adapter UI element: {e}")

    def on_ui_update(self, ui):
        """Update UI with WiFi adapter information"""
        if not self.wifi_display_enabled:
            return
        
        try:
            wifi_info = self._get_wifi_adapter_info()
            self._log("info", f"WiFi info retrieved: interface={wifi_info['interface_name']}, mac={wifi_info['mac_short']}, usb={wifi_info['is_usb']}, onboard={wifi_info['is_onboard']}")
            
            if not wifi_info['interface_name']:
                display_value = "N/A"
                self._log("info", "No interface found, displaying N/A")
            else:
                if self.wifi_display_format == "detailed":
                    # Detailed format: show interface name, MAC, and type
                    lines = [f"WIFI: {wifi_info['interface_name']}"]
                    if wifi_info['mac_address']:
                        lines.append(f"MAC: {wifi_info['mac_address']}")
                    
                    # Add USB/ONB indicator
                    if wifi_info['is_usb']:
                        lines.append("USB")
                    elif wifi_info['is_onboard']:
                        lines.append("ONB")
                    
                    # Add driver if enabled
                    if self.wifi_display_show_driver and wifi_info['driver']:
                        lines.append(f"DRV: {wifi_info['driver']}")
                    
                    display_value = "\n".join(lines)
                else:
                    # Compact format: show last 4 chars of MAC + USB/ONB
                    if wifi_info['mac_short']:
                        display_value = wifi_info['mac_short']
                    elif wifi_info['mac_address']:
                        # Fallback to full MAC if short not available
                        parts = wifi_info['mac_address'].split(':')
                        if len(parts) >= 2:
                            display_value = ':'.join(parts[-2:])
                        else:
                            display_value = wifi_info['interface_name']
                    else:
                        display_value = wifi_info['interface_name']
                    
                    # Add USB/ONB indicator
                    if wifi_info['is_usb']:
                        display_value += " USB"
                    elif wifi_info['is_onboard']:
                        display_value += " ONB"
                    
                    # Note: Driver not shown in compact format to keep it single-line
                    # User can enable detailed format if they want driver info
            
            # Update the UI element (use set directly like other plugins)
            try:
                ui.set('wifi_adapter', display_value)
                self._log("info", f"Updated WiFi display: {display_value}")
            except Exception as e:
                # Element might not exist yet, try to add it
                self._log("warning", f"Failed to set WiFi display, element may not exist: {e}")
                # Try to add it if it doesn't exist
                try:
                    position = self._get_display_position(ui)
                    if self.wifi_display_format == "detailed":
                        ui.add_element('wifi_adapter', Text(color=BLACK, value=display_value, position=position, font=fonts.Small))
                    else:
                        ui.add_element('wifi_adapter', LabeledValue(color=BLACK, label='WIFI', value=display_value, position=position, label_font=fonts.BoldSmall, text_font=fonts.Small, label_spacing=2))
                    self._log("info", f"Added WiFi adapter UI element on-the-fly")
                except Exception as e2:
                    self._log("error", f"Failed to add WiFi adapter UI element: {e2}")
        except Exception as e:
            self._log("error", f"Error updating WiFi adapter UI: {e}")

    def get_mode(self):
        """Get current detected mode"""
        return self.current_mode

    def is_gadget_mode(self):
        """Check if currently in gadget mode"""
        return self.current_mode == "gadget"

    def is_host_mode(self):
        """Check if currently in host mode"""
        return self.current_mode == "host"


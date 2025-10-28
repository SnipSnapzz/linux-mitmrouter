# mitmrouter.sh
A lightweight bash script that turns your Linux machine into a wireless access point with NAT routing. Perfect for lab testing, home networks, or temporary network setups.
## What It Does
This script automates the process of creating a Wi-Fi access point that bridges your wired LAN to wireless clients and routes traffic to the internet through your WAN interface. 
### It handles:
- Bridge setup between wired LAN and wireless interfaces
- DHCP server via dnsmasq for automatic IP assignment
- Wi-Fi AP via hostapd with WPA2 security
- NAT/routing via iptables to share your internet connection
## Prerequisites
### Required Commands
The script checks for these tools automatically:
- ip - network interface management
- bridge - bridge utilities
- hostapd - Wi-Fi access point daemon
- dnsmasq - DHCP and DNS server
- iptables - firewall and NAT rules
- Standard utilities: mktemp, pkill
## Installing Dependencies
### Debian/Ubuntu:
```
sudo apt-get install hostapd dnsmasq bridge-utils iptables iproute2
```
## Fedora/RHEL:
```
sudo dnf install hostapd dnsmasq bridge-utils iptables iproute
```
## Arch Linux:
```
sudo pacman -S hostapd dnsmasq bridge-utils iptables iproute2
```
## Configuration
Before running, edit the script to match your hardware and preferences:
```
Network Interfaces
WAN_IFACE="eth0"      # Your internet connection
LAN_IFACE="eth1"      # Wired LAN interface to bridge
WIFI_IFACE="wlan0"    # Wireless interface for AP
Wi-Fi Settings
WIFI_SSID="setec_astronomy"     # Network name
WIFI_PASSWORD="mypassword"      # WPA2 password (min 8 chars)
LAN Configuration
LAN_IP="192.168.200.1"           # Gateway IP
LAN_CIDR="192.168.200.0/24"      # Network range
LAN_DHCP_START="192.168.200.10"  # DHCP pool start
LAN_DHCP_END="192.168.200.100"   # DHCP pool end
LAN_DNS_SERVER="1.1.1.1"         # DNS for clients
```

## Usage
Starting the Router
`sudo ./mitmrouter.sh up`
This will:

- Create a bridge interface (br0)
- Add your LAN and Wi-Fi interfaces to the bridge
- Start dnsmasq for DHCP
- Launch hostapd to create the Wi-Fi AP
- Configure iptables for NAT

Clients can now connect to your Wi-Fi network and access the internet.
## Stopping the Router
`sudo ./mitmrouter.sh down`

This performs a clean teardown:
- Stops dnsmasq and hostapd
- Removes iptables rules
- Deletes the bridge
- Cleans up temporary config files
- Logs and Troubleshooting


hostapd logs: `/var/log/hostapd_br0.log`

### Script output
- All actions are logged to stdout with `==` prefix
## Common Issues
###  hostapd fails to start:

- Check that your wireless card supports AP mode: iw list | grep "Supported interface modes" -A 8
- Ensure no network manager is controlling the interface
- Verify the interface isn't already in use
### No internet on clients:
- Verify IP forwarding is enabled: sysctl net.ipv4.ip_forward
- Check that WAN_IFACE is correctly set and has internet access
- Review iptables rules: sudo iptables -t nat -L -v
### DHCP not working:
- Check dnsmasq is running: ps aux | grep dnsmasq
- Verify bridge has correct IP: ip addr show br0

## Network Topology
```
Internet
|
[WAN: eth0]
|
[Your Linux Box]
|
+-- [Bridge: br0] (192.168.200.1)
|
+-- [LAN: eth1] -----> Wired devices
|
+-- [Wi-Fi: wlan0] --> Wireless clients
(192.168.200.10-100)
```

## Security Notes
- This is a convenience script for controlled environments.
- Uses temporary config files that are cleaned up on teardown
- Runs as root (required for network configuration)
- Disables Network Manager control of interfaces
- Not recommended for production environments
- Do not use on systems with strict network policies
- Change the default password before use!

## Advanced Customization
- The script generates temporary dnsmasq and hostapd configs. You can modify the script's bring_up() function to customize:
- Wi-Fi channel and band (modify channel= and hw_mode= in hostapd config)
- DHCP lease time (currently 12h in dnsmasq config)
- Additional hostapd options (see man hostapd.conf)

## License
This is free and unencumbered software released into the public domain. Use at your own risk.
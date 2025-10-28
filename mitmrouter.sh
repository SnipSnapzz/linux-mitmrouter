#!/usr/bin/env bash
#
# simple_router.sh — lightweight AP + NAT helper
#
# This script is intended to be run as root (use sudo). It sets up a bridge,
# launches dnsmasq and hostapd, and configures NAT so devices that connect to
# the created Wi‑Fi AP can access the internet via your WAN interface.
#
# NOTE: This is a convenience script for lab / testing / home use.
# 
set -euo pipefail

# -------------------- USER-FACING CONFIG --------------------
BR_IFACE="br0"
WAN_IFACE="eth0"
LAN_IFACE="eth1"
WIFI_IFACE="wlan0"

WIFI_SSID="setec_astronomy"
WIFI_PASSWORD="mypassword"

LAN_IP="192.168.200.1"
LAN_CIDR="192.168.200.0/24"
LAN_NETMASK="255.255.255.0"
LAN_DHCP_START="192.168.200.10"
LAN_DHCP_END="192.168.200.100"
LAN_DNS_SERVER="1.1.1.1"
# ------------------------------------------------------------

# Temp files used to hold generated configs (these are created at runtime)
DNSMASQ_CONF=""
HOSTAPD_CONF=""

# list binaries we expect to exist on your machine
REQUIRED_CMDS=(ip bridge hostapd dnsmasq iptables mktemp pkill)

die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "== $*"; }

check_requirements() {
    for c in "${REQUIRED_CMDS[@]}"; do
        if ! command -v "$c" >/dev/null 2>&1; then
            die "Required command not found: $c — please install it and try again."
        fi
    done
}

ensure_root() {
    if [ "$EUID" -ne 0 ]; then
        die "This script must be run as root (try: sudo $0 up)"
    fi
}

cleanup_tmpfiles() {
    if [ -n "${DNSMASQ_CONF:-}" ] && [ -f "$DNSMASQ_CONF" ]; then rm -f "$DNSMASQ_CONF"; fi
    if [ -n "${HOSTAPD_CONF:-}" ] && [ -f "$HOSTAPD_CONF" ]; then rm -f "$HOSTAPD_CONF"; fi
}

teardown_bridge() {
    log "Tearing down bridge and interfaces (best-effort cleanup)."
    
    pkill -f "dnsmasq .*${DNSMASQ_CONF}" || true
    pkill -f "hostapd .*${HOSTAPD_CONF}" || true
    
    iptables -t nat -D POSTROUTING -o "$WAN_IFACE" -j MASQUERADE 2>/dev/null || true
    iptables -D FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || true
    iptables -D FORWARD -i "$BR_IFACE" -o "$WAN_IFACE" -j ACCEPT 2>/dev/null || true
    
    ip link set dev "$WIFI_IFACE" down 2>/dev/null || true
    ip link set dev "$LAN_IFACE" down 2>/dev/null || true
    
    if ip link show dev "$BR_IFACE" >/dev/null 2>&1; then
        bridge link show | grep -q "$LAN_IFACE" && bridge link set dev "$LAN_IFACE" nomaster || true
        ip link set dev "$BR_IFACE" down || true
        ip link delete "$BR_IFACE" type bridge || true
    fi
    
    cleanup_tmpfiles
    log "Takedown complete. Your machine should be back to normal."
}

bring_up() {
    log "Bringing up router (AP + NAT)."
    log "This will create temporary config files and launch dnsmasq + hostapd."
    
    DNSMASQ_CONF="$(mktemp /tmp/dnsmasq.conf.XXXXXX)"
    HOSTAPD_CONF="$(mktemp /tmp/hostapd.conf.XXXXXX)"
    
  cat >"$DNSMASQ_CONF" <<EOF
interface=${BR_IFACE}
bind-interfaces
dhcp-range=${LAN_DHCP_START},${LAN_DHCP_END},${LAN_NETMASK},12h
dhcp-option=6,${LAN_DNS_SERVER}
EOF
    
  cat >"$HOSTAPD_CONF" <<EOF
interface=${WIFI_IFACE}
bridge=${BR_IFACE}
ssid=${WIFI_SSID}
country_code=US
hw_mode=g
channel=11
wpa=2
wpa_passphrase=${WIFI_PASSWORD}
wpa_key_mgmt=WPA-PSK
wpa_pairwise=CCMP
ieee80211n=1
EOF
    
    ip link set dev "$WIFI_IFACE" down || true
    ip link set dev "$LAN_IFACE" down  || true
    
    if ! ip link show dev "$BR_IFACE" >/dev/null 2>&1; then
        log "Creating bridge device: $BR_IFACE"
        ip link add name "$BR_IFACE" type bridge
    fi
    
    log "Adding $LAN_IFACE to bridge $BR_IFACE"
    ip link set dev "$LAN_IFACE" master "$BR_IFACE" || true
    
    ip addr flush dev "$LAN_IFACE" || true
    ip link set dev "$LAN_IFACE" up
    ip link set dev "$WIFI_IFACE" up
    ip link set dev "$BR_IFACE" up
    
    log "Assigning $LAN_IP to $BR_IFACE"
    ip addr add "${LAN_IP}/24" dev "$BR_IFACE" || true
    
    log "Configuring NAT rules (iptables)."
    iptables -t nat -A POSTROUTING -o "$WAN_IFACE" -j MASQUERADE
    iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
    iptables -A FORWARD -i "$BR_IFACE" -o "$WAN_IFACE" -j ACCEPT
    
    log "Starting dnsmasq (config: $DNSMASQ_CONF)"
    dnsmasq -C "$DNSMASQ_CONF" || die "dnsmasq failed to start — aborting."
    
    log "Starting hostapd (config: $HOSTAPD_CONF) — logging to /var/log/hostapd_${BR_IFACE}.log"
    hostapd "$HOSTAPD_CONF" >/var/log/hostapd_${BR_IFACE}.log 2>&1 &
    
    sleep 1
    
    log "Router is up! SSID: ${WIFI_SSID}"
    log "Temporary config files: $DNSMASQ_CONF, $HOSTAPD_CONF"
    log "When done, run: sudo $0 down"
}

if [ "${1:-}" = "" ]; then
    echo "Usage: $0 up|down"
    exit 1
fi

ACTION="$1"

ensure_root
check_requirements

case "$ACTION" in
    up)
        bring_up
    ;;
    down)
        teardown_bridge
    ;;
    *)
        echo "Usage: $0 up|down"
        exit 2
    ;;
esac

exit 0

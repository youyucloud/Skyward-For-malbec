#!/system/bin/sh
# Keep the radio awake.
#
# The driver turns power save back on by itself, so setting it once at boot
# is not enough: it came back on when the interface associated. A sleeping
# radio makes a hotspot hold the acknowledgement of the address it offered
# until the next DTIM, and the recovery then shows a server that offered an
# address and never gave it.
say() { echo "wlan-ps: $*" > /dev/kmsg 2>/dev/null; }

while true; do
    if [ -e /sys/class/net/wlan0 ]; then
        if /vendor/bin/iw dev wlan0 get power_save 2>/dev/null | grep -q 'on'; then
            /vendor/bin/iw dev wlan0 set power_save off 2>/dev/null && say 'power save turned off again'
        fi
    fi
    sleep 3
done

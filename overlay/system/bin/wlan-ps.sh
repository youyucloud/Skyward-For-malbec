#!/system/bin/sh
# Bring the phone's WCN7750 up, then keep its radio awake and its address
# fixed.
#
# This runs as a service of its own, not as a oneshot: the driver's firmware
# download alone takes seconds, and the recovery's screen should not wait for
# it. The WLAN screen is opened by hand later, by which time this is done.
say() { echo "wlan-ps: $*" > /dev/kmsg 2>/dev/null; }

net=/sys/class/net/wlan0

bring_up() {
    [ -e "$net" ] && return 0

    # Skyward mounts the installed system's partitions as it starts; wait for them.
    waited=0
    while [ ! -f /vendor_dlkm/lib/modules/icnss2.ko ] && [ $waited -lt 60 ]; do
        sleep 1
        waited=$((waited + 1))
    done
    [ -f /vendor_dlkm/lib/modules/icnss2.ko ] || { say "no driver in vendor_dlkm"; return 1; }

    # The driver asks for this file while it probes, and asks from the top of
    # the loader's folders; /etc/firmware is the first one a recovery can write.
    mkdir -p /etc/firmware/wlan/qca_cld/wcn7750
    if [ -f /vendor/etc/wifi/wcn7750/WCNSS_qcom_cfg.ini ]; then
        cp -f /vendor/etc/wifi/wcn7750/WCNSS_qcom_cfg.ini /etc/firmware/wlan/qca_cld/wcn7750/
    else
        say "no WCNSS_qcom_cfg.ini in vendor"
    fi

    load() {
        for f in "$@"; do
            [ -f "$f" ] && insmod "$f" 2>/dev/null
        done
    }

    # rfkill is the kernel's own, in system_dlkm; cfg80211 follows it.
    load /system_dlkm/lib/modules/rfkill.ko
    load /lib/modules/cfg80211.ko /vendor_dlkm/lib/modules/cfg80211.ko

    # The chip's service modules first, the platform driver next, the driver last.
    for m in cnss_prealloc smem-mailbox cnss_nl qmi_helpers rproc_qcom_common \
             pdr_interface wlan_firmware_service cnss_plat_ipc_qmi_svc cnss_utils \
             icnss2 qca_cld3_wcn7750; do
        load "/vendor_dlkm/lib/modules/$m.ko"
    done

    # What tells the platform driver the chip may start.
    [ -e /sys/kernel/icnss/wpss_boot ] && echo 1 > /sys/kernel/icnss/wpss_boot 2>/dev/null

    # Poll finely: Skyward looks for the interface every tenth of a second too,
    # and the address can only be set while nobody has brought it up yet.
    waited=0
    while [ ! -e "$net" ] && [ $waited -lt 200 ]; do
        sleep 0.1
        waited=$((waited + 1))
    done
    [ -e "$net" ] && say "wlan0 is up" || say "the driver made no wlan0"
}

# The driver has no factory address for this port and picks a random one at
# every boot, so a hotspot sees a different client each time. Derive one from
# the SoC's serial number instead: the same on every boot of this unit, and
# different between units.
name_address() {
    serial=$(cat /sys/devices/soc0/serial_number 2>/dev/null)
    case "$serial" in
        ''|0) say "no serial number to name the address after"; return 0 ;;
    esac
    mac=$(printf "00:03:7f:%02x:%02x:%02x" $(( (serial >> 16) & 255 )) $(( (serial >> 8) & 255 )) $(( serial & 255 )))
    [ "$(cat "$net/address" 2>/dev/null)" = "$mac" ] && return 0

    # Never take down an interface someone else has already brought up: Skyward
    # starts its supplicant the moment the driver makes the interface, and
    # resetting the address under it leaves the WLAN screen waiting for a
    # supplicant that can no longer work. A random address for this boot is a
    # smaller loss than a WLAN that never comes on.
    flags=$(cat "$net/flags" 2>/dev/null)
    case "$flags" in
        '') return 0 ;;
    esac
    if [ $(( flags & 1 )) -ne 0 ]; then
        say "the interface is already up, keeping its address"
        return 0
    fi

    tried=0
    while [ $tried -lt 10 ]; do
        ifconfig wlan0 down 2>/dev/null
        if ifconfig wlan0 hw ether "$mac" 2>/dev/null; then
            say "address is $mac"
            return 0
        fi
        tried=$((tried + 1))
        sleep 1
    done
    say "the address would not be taken"
}

bring_up
if [ -e "$net" ]; then
    /vendor/bin/iw dev wlan0 link 2>/dev/null | grep -q Connected || name_address
fi

# The driver puts the radio to sleep between beacons by default, and turns
# the setting back on by itself, so it is kept off from here on.
while true; do
    if [ -e "$net" ]; then
        if /vendor/bin/iw dev wlan0 get power_save 2>/dev/null | grep -q 'on'; then
            /vendor/bin/iw dev wlan0 set power_save off 2>/dev/null && say 'power save turned off again'
        fi
    fi
    sleep 3
done

#!/system/bin/sh
# Bring the WCN7750 up inside the recovery, before the WLAN screen is used.
#
# Skyward's module loader needs every module a driver depends on in the same
# folder it loads the driver from, and the ported vendor's modules.dep names
# rfkill.ko from system_dlkm. So the driver is loaded here instead, in the
# order its symbols need, with the driver's configuration file placed where
# the recovery's firmware loader looks first.
#
# Started once by [[service]] in device.toml; ends 0 whatever happened, so a
# phone whose WLAN stays down still reaches the rest of the recovery.

say() { echo "wlan-up: $*" > /dev/kmsg 2>/dev/null; }

net=/sys/class/net/wlan0
[ -e "$net" ] && exit 0

# Skyward mounts the installed system's partitions as it starts; wait for them.
waited=0
while [ ! -f /vendor_dlkm/lib/modules/icnss2.ko ] && [ $waited -lt 60 ]; do
    sleep 1
    waited=$((waited + 1))
done
[ -f /vendor_dlkm/lib/modules/icnss2.ko ] || { say "no driver in vendor_dlkm"; exit 0; }

# The driver asks for this file while it probes, and asks from the top of the
# loader's folders; /etc/firmware is the first one a recovery can write.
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

waited=0
while [ ! -e "$net" ] && [ $waited -lt 20 ]; do
    sleep 1
    waited=$((waited + 1))
done

# The driver has no factory address for this port and picks a random one at
# every boot, so a hotspot sees a different client each time and the ones it
# remembers pile up. Derive one from the SoC's serial number instead: the same
# on every boot of this unit, and different between units.
serial=$(cat /sys/devices/soc0/serial_number 2>/dev/null)
case "$serial" in
    ''|0) say "no serial number to name the address after" ;;
    *)
        mac=$(printf "00:03:7f:%02x:%02x:%02x" $(( (serial >> 16) & 255 )) $(( (serial >> 8) & 255 )) $(( serial & 255 )))
        # The interface shows up before the driver will take an address for it,
        # so the first try often comes too early; keep asking, but not for long
        # enough to hold the start up.
        tried=0
        while [ $tried -lt 10 ]; do
            ifconfig wlan0 down 2>/dev/null
            if ifconfig wlan0 hw ether "$mac" 2>/dev/null; then
                say "address is $mac"
                break
            fi
            tried=$((tried + 1))
            sleep 1
        done
        [ $tried -ge 10 ] && say "the address would not be taken"
        ifconfig wlan0 up 2>/dev/null
        ;;
esac

# The driver puts the radio to sleep between beacons by default. A hotspot
# then holds its acknowledgement of the address it offered until the next
# DTIM, and the recovery sees a server that offered an address and never gave
# it. Keep the radio awake; a recovery is on a charger and has no battery to
# save.
if [ -e "$net" ] && [ -x /vendor/bin/iw ]; then
    /vendor/bin/iw dev wlan0 set power_save off 2>/dev/null
fi

[ -e "$net" ] && say "wlan0 is up" || say "the driver made no wlan0"
exit 0

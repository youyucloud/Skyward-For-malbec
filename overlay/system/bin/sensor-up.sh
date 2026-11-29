#!/system/bin/sh
# Hand over what the sensor service opens, as the phone's own init does before
# it starts the service: in a recovery nothing else does.
for p in /dev/fastrpc-adsp-secure /dev/fastrpc-adsp; do
    [ -e "$p" ] && chmod 0666 "$p" 2>/dev/null
done
for p in /sys/power/wake_lock /sys/power/wake_unlock; do
    [ -e "$p" ] && chmod 0666 "$p" 2>/dev/null
done
exit 0

#!/system/bin/sh
# SAM-A325x_optimizer :: service.sh
MODDIR="${0%/*}"
CONF_FILE="/data/adb/SAM-A325x_optimizer/config.conf"

# Skip if user disabled drift guard in WebUI
if [ -r "$CONF_FILE" ] && grep -qx 'REAPPLY_ON_BOOT=0' "$CONF_FILE" 2>/dev/null; then
    exit 0
fi

_w=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$_w" -lt 60 ]; do
    sleep 2
    _w=$((_w + 1))
done
sleep 5

exec sh "$MODDIR/common.sh" reapply
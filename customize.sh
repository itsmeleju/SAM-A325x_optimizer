#!/system/bin/sh
# SAM-A325x_optimizer :: customize.sh

SKIPUNZIP=0
MODPATH="${MODPATH:-${0%/*}}"
STATE_DIR="/data/adb/SAM-A325x_optimizer"
CONF_FILE="$STATE_DIR/config.conf"

# Wait for Volume Up (continue) or Volume Down (exit)
# Returns 0 for UP, 1 for DOWN, 2 on timeout/unavailable
wait_vol_key() {
    if command -v keycheck >/dev/null 2>&1; then
        keycheck
        _kc=$?
        [ "$_kc" -eq 42 ] && return 0
        [ "$_kc" -eq 41 ] && return 1
    fi

    if ! command -v getevent >/dev/null 2>&1; then
        return 2
    fi

    _key=""
    if command -v timeout >/dev/null 2>&1; then
        _key="$(timeout 30 getevent -ql 2>/dev/null | awk '
            /KEY_VOLUMEUP/   && /DOWN/ { print "UP";   exit }
            /KEY_VOLUMEDOWN/ && /DOWN/ { print "DOWN"; exit }
        ')"
    else
        _key="$(getevent -ql 2>/dev/null | awk '
            /KEY_VOLUMEUP/   && /DOWN/ { print "UP";   exit }
            /KEY_VOLUMEDOWN/ && /DOWN/ { print "DOWN"; exit }
        ')"
    fi

    case "$_key" in
        UP)   return 0 ;;
        DOWN) return 1 ;;
        *)    return 2 ;;
    esac
}

ui_print "=========================================="
ui_print "   SAM-A325x_optimizer :: v1.0.0"
ui_print "   Author: NoobieThingZ"
ui_print "=========================================="

MODEL="$(getprop ro.product.model 2>/dev/null)"
DEVICE="$(getprop ro.product.device 2>/dev/null)"
VDEVICE="$(getprop ro.product.vendor.device 2>/dev/null)"
KERNEL="$(uname -r 2>/dev/null)"

ui_print "[*] Model  : ${MODEL:-unknown} (${DEVICE:-unknown})"
[ -n "$VDEVICE" ] && ui_print "[*] Vendor : $VDEVICE"
ui_print "[*] Kernel : ${KERNEL:-unknown}"

case "${MODEL}${DEVICE}${VDEVICE}" in
    *A325*|*a32*|*a325*)
        ui_print "[OK] Galaxy A32 4G (SM-A325x) detected."
        ;;
    *)
        ui_print "[WARN] Non-SM-A325x model reported (may be spoofed/GSI)."
        ui_print "       All tweaks safely skip unsupported kernel nodes."
        ui_print "------------------------------------------"
        ui_print "  [Vol +] Continue installation"
        ui_print "  [Vol -] Exit / Skip installation"
        ui_print "  Waiting for key press (30s timeout)..."
        ui_print "------------------------------------------"
        wait_vol_key
        _vk=$?
        if [ "$_vk" -eq 0 ]; then
            ui_print "[OK] Volume UP detected — continuing installation."
        elif [ "$_vk" -eq 1 ]; then
            abort "[SKIP] Volume DOWN detected — installation cancelled."
        else
            abort "[SKIP] No Volume UP input received — installation aborted safely."
        fi
        ;;
esac

mkdir -p "$STATE_DIR"
chmod 0700 "$STATE_DIR"

# Preserve existing config across module updates
if [ ! -f "$CONF_FILE" ]; then
    cat > "$CONF_FILE" <<'EOF'
PROFILE=daily
ZRAM_SIZE_BYTES=3221225472
ZRAM_ALGO=lz4
ZRAM_MAX_STREAMS=4
VM_SWAPPINESS=80
VM_VFS_CACHE_PRESSURE=60
VM_DIRTY_BYTES=67108864
VM_DIRTY_BG_BYTES=16777216
VM_DIRTY_EXPIRE_CS=1500
VM_DIRTY_WRITEBACK_CS=500
VM_MIN_FREE_KB=12288
VM_EXTRA_FREE_KB=24576
VM_WATERMARK_SCALE=15
VM_STAT_INTERVAL=15
LMK_PROFILE=daily
NET_CC=bbr
IO_SCHED=mq-deadline
IO_READ_AHEAD_KB=128
IO_NR_REQUESTS=64
GPU_ENABLED=0
GPU_MIN_KHZ=0
GPU_MAX_KHZ=0
REAPPLY_ON_BOOT=1
EOF
    chmod 0600 "$CONF_FILE"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
for _f in common.sh post-fs-data.sh service.sh action.sh webui_api.sh uninstall.sh; do
    [ -f "$MODPATH/$_f" ] && set_perm "$MODPATH/$_f" 0 0 0755
done

# Note: do not force custom SELinux contexts on webroot/ (KernelSU handles it)
ui_print "[OK] Permissions set & state dir initialized."
ui_print "[*] Reboot once, then open WebUI or tap Action."
ui_print "=========================================="
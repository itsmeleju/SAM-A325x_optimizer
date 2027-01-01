#!/system/bin/sh
# SAM-A325x_optimizer :: webui_api.sh

MODDIR="${0%/*}"
. "$MODDIR/common.sh" || exit 1

UPDATE_URL_FALLBACK="https://raw.githubusercontent.com/itsmeleju/SAM-A325x_optimizer/main/update.json"

json_esc() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk 'BEGIN{ORS=""} {if(NR>1) printf "\\n"; gsub(/\r/,""); printf "%s",$0}'
}

json_list_str() {
    _first=1
    printf '['
    for _item in $1; do
        [ -n "$_item" ] || continue
        [ "$_first" -eq 0 ] && printf ','
        printf '"%s"' "$(json_esc "$_item")"
        _first=0
    done
    printf ']'
}

json_list_num() {
    _first=1
    printf '['
    for _item in $1; do
        is_uint "$_item" || continue
        [ "$_first" -eq 0 ] && printf ','
        printf '%s' "$_item"
        _first=0
    done
    printf ']'
}

fetch_url() {
    _url="$1"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --max-time 8 "$_url" 2>/dev/null
    elif command -v wget >/dev/null 2>&1; then
        wget -qO- -T 8 "$_url" 2>/dev/null
    else
        return 127
    fi
}

cmd_status() {
    load_config
    detect_gpu

    _ver="$(grep '^version=' "$MODDIR/module.prop" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r')"
    _vc="$(grep '^versionCode=' "$MODDIR/module.prop" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r')"
    is_uint "$_vc" || _vc=100

    _model="$(getprop ro.product.model 2>/dev/null)"
    _dev="$(getprop ro.product.device 2>/dev/null)"
    _kern="$(uname -r 2>/dev/null)"

    _cb="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)"
    _lb="$(cat "$BOOT_ID_FILE" 2>/dev/null)"
    _boot_ok=false
    [ -n "$_cb" ] && [ "$_cb" = "$_lb" ] && _boot_ok=true

    _nrb=false
    [ -f "$REBOOT_FLAG_FILE" ] && _nrb=true
    _nrbr=""
    [ -r "$REBOOT_REASON_FILE" ] && _nrbr="$(tr '\n' '; ' < "$REBOOT_REASON_FILE" 2>/dev/null | sed 's/; $//')"

    _mt="$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null)"
    _ma="$(awk '/^MemAvailable:/{print $2}' /proc/meminfo 2>/dev/null)"
    _st="$(awk '/^SwapTotal:/{print $2}' /proc/meminfo 2>/dev/null)"
    _sf="$(awk '/^SwapFree:/{print $2}' /proc/meminfo 2>/dev/null)"
    _dt="$(awk '/^Dirty:/{print $2}' /proc/meminfo 2>/dev/null)"
    _cma="$(awk '/^CmaTotal:/{print $2}' /proc/meminfo 2>/dev/null)"
    is_uint "$_mt" || _mt=0; is_uint "$_ma" || _ma=0
    is_uint "$_st" || _st=0; is_uint "$_sf" || _sf=0
    _su=$((_st - _sf)); [ "$_su" -lt 0 ] && _su=0
    is_uint "$_dt" || _dt=0; is_uint "$_cma" || _cma=0

    _zp=false; _za=false; _zsz=0; _zalgo=""; _zstr=0; _zavail=""
    if [ -e /sys/block/zram0 ]; then
        _zp=true
        grep -q '/dev/block/zram0' /proc/swaps 2>/dev/null && _za=true
        _zsz="$(cat /sys/block/zram0/disksize 2>/dev/null)"; is_uint "$_zsz" || _zsz=0
        _zalgo="$(bracket_val /sys/block/zram0/comp_algorithm)"
        _zavail="$(sed 's/\[//g; s/\]//g' /sys/block/zram0/comp_algorithm 2>/dev/null)"
        _zstr="$(cat /sys/block/zram0/max_comp_streams 2>/dev/null)"; is_uint "$_zstr" || _zstr=0
    fi

    _r_sw="$(cat /proc/sys/vm/swappiness 2>/dev/null)"; is_uint "$_r_sw" || _r_sw=0
    _r_vfs="$(cat /proc/sys/vm/vfs_cache_pressure 2>/dev/null)"; is_uint "$_r_vfs" || _r_vfs=0
    _r_db="$(cat /proc/sys/vm/dirty_bytes 2>/dev/null)"; is_uint "$_r_db" || _r_db=0
    _r_dbg="$(cat /proc/sys/vm/dirty_background_bytes 2>/dev/null)"; is_uint "$_r_dbg" || _r_dbg=0
    _r_de="$(cat /proc/sys/vm/dirty_expire_centisecs 2>/dev/null)"; is_uint "$_r_de" || _r_de=0
    _r_dw="$(cat /proc/sys/vm/dirty_writeback_centisecs 2>/dev/null)"; is_uint "$_r_dw" || _r_dw=0
    _r_mf="$(cat /proc/sys/vm/min_free_kbytes 2>/dev/null)"; is_uint "$_r_mf" || _r_mf=0
    _r_ef="$(cat /proc/sys/vm/extra_free_kbytes 2>/dev/null)"; is_uint "$_r_ef" || _r_ef=0
    _r_wm="$(cat /proc/sys/vm/watermark_scale_factor 2>/dev/null)"; is_uint "$_r_wm" || _r_wm=0
    _r_cu="$(cat /proc/sys/vm/compact_unevictable_allowed 2>/dev/null)"; is_uint "$_r_cu" || _r_cu=0
    _r_od="$(cat /proc/sys/vm/oom_dump_tasks 2>/dev/null)"; is_uint "$_r_od" || _r_od=0
    _r_si="$(cat /proc/sys/vm/stat_interval 2>/dev/null)"; is_uint "$_r_si" || _r_si=0
    _r_pc="$(cat /proc/sys/vm/page-cluster 2>/dev/null)"; is_uint "$_r_pc" || _r_pc=0

    _psi=false; [ -r /proc/pressure/memory ] && _psi=true
    _lp="$(getprop ro.lmk.psi_partial_stall_ms 2>/dev/null)"
    _lc="$(getprop ro.lmk.psi_complete_stall_ms 2>/dev/null)"
    _ls="$(getprop ro.lmk.swap_free_low_percentage 2>/dev/null)"
    _lt="$(getprop ro.lmk.thrashing_limit 2>/dev/null)"

    _ncc="$(norm "$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)")"
    _ncc_av="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
    _nqd="$(norm "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null)")"

    _ios="$(bracket_val /sys/block/mmcblk0/queue/scheduler)"
    _ios_av="$(sed 's/\[//g; s/\]//g' /sys/block/mmcblk0/queue/scheduler 2>/dev/null)"
    _ira="$(cat /sys/block/mmcblk0/queue/read_ahead_kb 2>/dev/null)"; is_uint "$_ira" || _ira=0
    _inr="$(cat /sys/block/mmcblk0/queue/nr_requests 2>/dev/null)"; is_uint "$_inr" || _inr=0

    _lmhz=0; _bmhz=0; _lgov=""; _bgov=""
    for _pol in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -d "$_pol" ] || continue
        _mf="$(cat "$_pol/cpuinfo_max_freq" 2>/dev/null)"
        _cf="$(cat "$_pol/scaling_cur_freq" 2>/dev/null)"
        _gv="$(cat "$_pol/scaling_governor" 2>/dev/null)"
        is_uint "$_cf" || _cf=0
        if is_uint "$_mf" && [ "$_mf" -ge 1900000 ]; then
            _bmhz=$((_cf / 1000)); _bgov="$_gv"
        else
            _lmhz=$((_cf / 1000)); _lgov="$_gv"
        fi
    done

    _gmin_all=0; _gmax_all=0
    if [ "$GPU_AVAIL_COUNT" -gt 0 ]; then
        _gmin_all="$(printf '%s\n' "$GPU_AVAIL_LIST" | head -n 1)"
        _gmax_all="$(printf '%s\n' "$GPU_AVAIL_LIST" | tail -n 1)"
    fi
    _gcmin="$GPU_MIN_KHZ"; _gcmax="$GPU_MAX_KHZ"
    [ "$_gcmin" -eq 0 ] && _gcmin="$_gmin_all"
    [ "$_gcmax" -eq 0 ] && _gcmax="$_gmax_all"

    printf '{'
    printf '"ok":true,'
    printf '"version":"%s","versionCode":%s,' "$(json_esc "$_ver")" "$_vc"
    printf '"model":"%s","device":"%s","kernel":"%s",' "$(json_esc "$_model")" "$(json_esc "$_dev")" "$(json_esc "$_kern")"
    printf '"bootApplied":%s,"profile":"%s","reapplyOnBoot":%s,' "$_boot_ok" "$(json_esc "$PROFILE")" "$([ "$REAPPLY_ON_BOOT" = "1" ] && echo true || echo false)"
    printf '"needsReboot":%s,"rebootReasons":"%s",' "$_nrb" "$(json_esc "$_nrbr")"
    printf '"mem":{"totalKb":%s,"availKb":%s,"swapTotalKb":%s,"swapUsedKb":%s,"dirtyKb":%s,"cmaTotalKb":%s},' "$_mt" "$_ma" "$_st" "$_su" "$_dt" "$_cma"
    printf '"zram":{"present":%s,"active":%s,"diskBytes":%s,"algo":"%s","availAlgos":%s,"streams":%s},' "$_zp" "$_za" "$_zsz" "$(json_esc "$_zalgo")" "$(json_list_str "$_zavail")" "$_zstr"
    printf '"vm":{"swappiness":%s,"vfsCachePressure":%s,"dirtyBytes":%s,"dirtyBgBytes":%s,"dirtyExpire":%s,"dirtyWriteback":%s,"minFreeKb":%s,"extraFreeKb":%s,"watermarkScale":%s,"compactUnevictable":%s,"oomDumpTasks":%s,"statInterval":%s,"pageCluster":%s},' \
        "$_r_sw" "$_r_vfs" "$_r_db" "$_r_dbg" "$_r_de" "$_r_dw" "$_r_mf" "$_r_ef" "$_r_wm" "$_r_cu" "$_r_od" "$_r_si" "$_r_pc"
    printf '"lmk":{"psiSupported":%s,"profile":"%s","partialMs":"%s","completeMs":"%s","swapLowPct":"%s","thrashing":"%s"},' \
        "$_psi" "$(json_esc "$LMK_PROFILE")" "$(json_esc "$_lp")" "$(json_esc "$_lc")" "$(json_esc "$_ls")" "$(json_esc "$_lt")"
    printf '"net":{"cc":"%s","availCc":%s,"qdisc":"%s"},' "$(json_esc "$_ncc")" "$(json_list_str "$_ncc_av")" "$(json_esc "$_nqd")"
    printf '"io":{"scheduler":"%s","availSched":%s,"readAheadKb":%s,"nrRequests":%s},' "$(json_esc "$_ios")" "$(json_list_str "$_ios_av")" "$_ira" "$_inr"
    printf '"cpu":{"littleMhz":%s,"bigMhz":%s,"littleGov":"%s","bigGov":"%s"},' "$_lmhz" "$_bmhz" "$(json_esc "$_lgov")" "$(json_esc "$_bgov")"
    printf '"gpu":{"backend":"%s","enabled":%s,"curKhz":%s,"minKhz":%s,"maxKhz":%s,"cfgMinKhz":%s,"cfgMaxKhz":%s,"availKhz":%s}' \
        "$(json_esc "$GPU_BACKEND")" "$([ "$GPU_ENABLED" = "1" ] && echo true || echo false)" "$GPU_CUR_KHZ" "$_gmin_all" "$_gmax_all" "$_gcmin" "$_gcmax" "$(json_list_num "$(printf '%s' "$GPU_AVAIL_LIST" | tr '\n' ' ')")"
    printf '}\n'
}

reply_ok() {
    _nrb="${1:-false}"
    _msg="$2"
    printf '{"ok":true,"needsReboot":%s,"message":"%s"}\n' "$_nrb" "$(json_esc "$_msg")"
}

reply_err() {
    printf '{"ok":false,"needsReboot":false,"message":"%s"}\n' "$(json_esc "$1")"
}

case "$1" in
    status)
        cmd_status
        ;;
    set_profile)
        _p="$2"
        case "$_p" in daily|battery|gaming) ;; *) reply_err "Invalid profile"; exit 1 ;; esac
        load_config
        _prev_lmk="$LMK_PROFILE"
        apply_profile_preset "$_p"
        save_config
        sh "$MODDIR/common.sh" apply_live
        _zr=$?
        _nrb=false
        _msg="Switched to $(printf '%s' "$_p" | tr 'a-z' 'A-Z') profile live (no reboot needed)."
        if [ "$_prev_lmk" != "$LMK_PROFILE" ]; then
            sh "$MODDIR/common.sh" apply_lmk >/dev/null 2>&1
            _nrb=true
            _msg="Switched to $(printf '%s' "$_p" | tr 'a-z' 'A-Z') live. Reboot required for LMKD pressure change."
        fi
        if [ "$_zr" -eq 2 ]; then
            _nrb=true
            _msg="Profile applied live; ZRAM resize deferred (high swap) — reboot to apply."
        fi
        reply_ok "$_nrb" "$_msg"
        ;;
    set_zram)
        _sz="$2"; _al="$3"; _st="$4"
        if ! is_uint "$_sz" || [ "$_sz" -lt 1073741824 ] || [ "$_sz" -gt 6442450944 ]; then
            reply_err "Invalid ZRAM size (1–6 GiB)"; exit 1
        fi
        case "$_al" in lz4|lz4hc|zstd|lzo-rle|lzo) ;; *) reply_err "Unsupported ZRAM algo"; exit 1 ;; esac
        if ! is_uint "$_st" || [ "$_st" -lt 1 ] || [ "$_st" -gt 8 ]; then
            reply_err "Streams must be 1–8"; exit 1
        fi
        load_config
        ZRAM_SIZE_BYTES="$_sz"; ZRAM_ALGO="$_al"; ZRAM_MAX_STREAMS="$_st"
        save_config
        sh "$MODDIR/common.sh" apply_zram
        _zr=$?
        if [ "$_zr" -eq 2 ]; then
            reply_ok true "ZRAM saved. Swap usage too high for live resize — reboot required."
        elif [ "$_zr" -eq 0 ]; then
            reply_ok false "ZRAM applied live (no reboot needed)."
        else
            reply_err "ZRAM change failed or node unsupported."
        fi
        ;;
    set_vm)
        _sw="$2"; _vfs="$3"; _dmb="$4"; _dbgmb="$5"; _exp="$6"; _wb="$7"; _mf="$8"; _ef="$9"; _wm="${10}"; _si="${11}"
        for _x in "$_sw" "$_vfs" "$_dmb" "$_dbgmb" "$_exp" "$_wb" "$_mf" "$_ef" "$_wm" "$_si"; do
            is_uint "$_x" || { reply_err "All VM fields must be integers"; exit 1; }
        done
        [ "$_sw" -gt 200 ] && { reply_err "Swappiness must be 0–200"; exit 1; }
        [ "$_dmb" -lt 16 ] || [ "$_dmb" -gt 256 ] && { reply_err "Dirty limit must be 16–256 MB"; exit 1; }
        [ "$_dbgmb" -lt 4 ] || [ "$_dbgmb" -gt 128 ] && { reply_err "Dirty bg limit must be 4–128 MB"; exit 1; }
        [ "$_dbgmb" -ge "$_dmb" ] && _dbgmb=$((_dmb / 4))
        load_config
        VM_SWAPPINESS="$_sw"
        VM_VFS_CACHE_PRESSURE="$_vfs"
        VM_DIRTY_BYTES=$((_dmb * 1048576))
        VM_DIRTY_BG_BYTES=$((_dbgmb * 1048576))
        VM_DIRTY_EXPIRE_CS="$_exp"
        VM_DIRTY_WRITEBACK_CS="$_wb"
        VM_MIN_FREE_KB="$_mf"
        VM_EXTRA_FREE_KB="$_ef"
        VM_WATERMARK_SCALE="$_wm"
        VM_STAT_INTERVAL="$_si"
        save_config
        sh "$MODDIR/common.sh" apply_vm
        reply_ok false "VM tunables applied live (no reboot needed)."
        ;;
    set_lmk)
        _lp="$2"
        case "$_lp" in battery|daily|gaming) ;; *) reply_err "Invalid LMK profile"; exit 1 ;; esac
        load_config
        LMK_PROFILE="$_lp"
        save_config
        sh "$MODDIR/common.sh" apply_lmk
        reply_ok true "LMKD pressure profile set to $_lp — reboot required for lmkd."
        ;;
    set_io)
        _sc="$2"; _ra="$3"; _nr="$4"
        case "$_sc" in mq-deadline|deadline|bfq|noop|none) ;; *) reply_err "Invalid scheduler"; exit 1 ;; esac
        { ! is_uint "$_ra" || [ "$_ra" -lt 16 ] || [ "$_ra" -gt 1024 ]; } && { reply_err "read_ahead_kb must be 16–1024"; exit 1; }
        { ! is_uint "$_nr" || [ "$_nr" -lt 16 ] || [ "$_nr" -gt 512 ]; } && { reply_err "nr_requests must be 16–512"; exit 1; }
        load_config
        IO_SCHED="$_sc"; IO_READ_AHEAD_KB="$_ra"; IO_NR_REQUESTS="$_nr"
        save_config
        sh "$MODDIR/common.sh" apply_io
        reply_ok false "eMMC & EROFS I/O applied live (no reboot needed)."
        ;;
    set_net)
        _cc="$2"
        case "$_cc" in bbr|cubic|reno|westwood|vegas) ;; *) reply_err "Unsupported CC algorithm"; exit 1 ;; esac
        load_config
        NET_CC="$_cc"
        save_config
        sh "$MODDIR/common.sh" apply_net
        reply_ok false "Network congestion control applied live (no reboot needed)."
        ;;
    set_gpu)
        _en="$2"; _mn="$3"; _mx="$4"
        case "$_en" in 0|1) ;; *) reply_err "GPU switch must be 0 or 1"; exit 1 ;; esac
        is_uint "$_mn" || _mn=0
        is_uint "$_mx" || _mx=0
        load_config
        GPU_ENABLED="$_en"; GPU_MIN_KHZ="$_mn"; GPU_MAX_KHZ="$_mx"
        save_config
        sh "$MODDIR/common.sh" apply_gpu
        if [ "$_en" = "0" ]; then
            reply_ok false "GPU control OFF — released lock to avoid conflicts (no reboot needed)."
        else
            reply_ok false "GPU settings applied live (no reboot needed)."
        fi
        ;;
    set_reapply)
        case "$2" in 0|1) ;; *) reply_err "Invalid flag"; exit 1 ;; esac
        load_config; REAPPLY_ON_BOOT="$2"; save_config
        reply_ok false "Post-boot drift guard updated (takes effect on next boot)."
        ;;
    compact_mem)
        if [ -w /proc/sys/vm/compact_memory ]; then
            printf '1\n' > /proc/sys/vm/compact_memory 2>/dev/null
            reply_ok false "Memory compaction triggered live."
        else
            reply_err "compact_memory node unavailable."
        fi
        ;;
    drop_caches)
        sync 2>/dev/null
        if [ -w /proc/sys/vm/drop_caches ]; then
            printf '3\n' > /proc/sys/vm/drop_caches 2>/dev/null
            reply_ok false "Pagecache dropped live (first app opens may reload briefly)."
        else
            reply_err "drop_caches node unavailable."
        fi
        ;;
    verify)
        sh "$MODDIR/action.sh"
        ;;
    local_changelog)
        [ -r "$MODDIR/changelog.md" ] && cat "$MODDIR/changelog.md" || echo "No local changelog found."
        ;;
    check_update)
        _uurl="$(grep '^updateJson=' "$MODDIR/module.prop" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r')"
        [ -z "$_uurl" ] && _uurl="$UPDATE_URL_FALLBACK"
        _raw="$(fetch_url "$_uurl")"
        if [ -z "$_raw" ]; then
            printf '{"ok":false,"message":"Could not reach GitHub (offline or missing curl/wget)."}\n'
            exit 0
        fi
        _rver="$(printf '%s' "$_raw" | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"
        _rvc="$(printf '%s' "$_raw" | sed -n 's/.*"versionCode"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' | head -n1)"
        _rzip="$(printf '%s' "$_raw" | sed -n 's/.*"zipUrl"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"
        _rcl_url="$(printf '%s' "$_raw" | sed -n 's/.*"changelog"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"
        is_uint "$_rvc" || _rvc=0
        _rcl=""
        [ -n "$_rcl_url" ] && _rcl="$(fetch_url "$_rcl_url")"
        printf '{"ok":true,"version":"%s","versionCode":%s,"zipUrl":"%s","changelog":"%s"}\n' \
            "$(json_esc "$_rver")" "$_rvc" "$(json_esc "$_rzip")" "$(json_esc "$_rcl")"
        ;;
    reboot)
        sync 2>/dev/null
        svc power reboot 2>/dev/null || reboot 2>/dev/null
        reply_ok false "Reboot signal sent."
        ;;
    *)
        reply_err "Unknown command: $1"
        exit 1
        ;;
esac
#!/system/bin/sh
# SAM-A325x_optimizer :: common.sh
# Usage: common.sh <boot|reapply|verify|apply_live|apply_zram|apply_vm|apply_lmk|apply_io|apply_net|apply_gpu>

STATE_DIR="/data/adb/SAM-A325x_optimizer"
CONF_FILE="$STATE_DIR/config.conf"
LOG_FILE="$STATE_DIR/boot.log"
BOOT_ID_FILE="$STATE_DIR/last_boot_id"
GPU_OWNED_FILE="$STATE_DIR/gpu_owned"
REBOOT_FLAG_FILE="$STATE_DIR/needs_reboot"
REBOOT_REASON_FILE="$STATE_DIR/reboot_reason"
LOCK_FILE="$STATE_DIR/.run.lock"

mkdir -p "$STATE_DIR"
chmod 0700 "$STATE_DIR" 2>/dev/null || true

OK_CNT=0
SKIP_CNT=0
ERR_CNT=0
DRIFT_CNT=0

log() {
    printf '%s\n' "$1" >> "$LOG_FILE"
}

is_uint() {
    case "$1" in
        ''|*[!0-9]*) return 1 ;;
        *) return 0 ;;
    esac
}

norm() {
    printf '%s' "$1" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//'
}

bracket_val() {
    sed -n 's/.*\[\([^]]*\)\].*/\1/p' "$1" 2>/dev/null | head -n 1
}

init_defaults() {
    PROFILE="daily"
    ZRAM_SIZE_BYTES="3221225472"
    ZRAM_ALGO="lz4"
    ZRAM_MAX_STREAMS="4"
    VM_SWAPPINESS="80"
    VM_VFS_CACHE_PRESSURE="60"
    VM_DIRTY_BYTES="67108864"
    VM_DIRTY_BG_BYTES="16777216"
    VM_DIRTY_EXPIRE_CS="1500"
    VM_DIRTY_WRITEBACK_CS="500"
    VM_MIN_FREE_KB="12288"
    VM_EXTRA_FREE_KB="24576"
    VM_WATERMARK_SCALE="15"
    VM_STAT_INTERVAL="15"
    LMK_PROFILE="daily"
    NET_CC="bbr"
    IO_SCHED="mq-deadline"
    IO_READ_AHEAD_KB="128"
    IO_NR_REQUESTS="64"
    GPU_ENABLED="0"
    GPU_MIN_KHZ="0"
    GPU_MAX_KHZ="0"
    REAPPLY_ON_BOOT="1"
}

load_config() {
    init_defaults
    [ -r "$CONF_FILE" ] || return 0
    while IFS='=' read -r _k _v; do
        _v="$(printf '%s' "$_v" | tr -d '\r')"
        case "$_k" in
            PROFILE)               PROFILE="$_v" ;;
            ZRAM_SIZE_BYTES)       is_uint "$_v" && ZRAM_SIZE_BYTES="$_v" ;;
            ZRAM_ALGO)             ZRAM_ALGO="$_v" ;;
            ZRAM_MAX_STREAMS)      is_uint "$_v" && ZRAM_MAX_STREAMS="$_v" ;;
            VM_SWAPPINESS)         is_uint "$_v" && VM_SWAPPINESS="$_v" ;;
            VM_VFS_CACHE_PRESSURE) is_uint "$_v" && VM_VFS_CACHE_PRESSURE="$_v" ;;
            VM_DIRTY_BYTES)        is_uint "$_v" && VM_DIRTY_BYTES="$_v" ;;
            VM_DIRTY_BG_BYTES)     is_uint "$_v" && VM_DIRTY_BG_BYTES="$_v" ;;
            VM_DIRTY_EXPIRE_CS)    is_uint "$_v" && VM_DIRTY_EXPIRE_CS="$_v" ;;
            VM_DIRTY_WRITEBACK_CS) is_uint "$_v" && VM_DIRTY_WRITEBACK_CS="$_v" ;;
            VM_MIN_FREE_KB)        is_uint "$_v" && VM_MIN_FREE_KB="$_v" ;;
            VM_EXTRA_FREE_KB)      is_uint "$_v" && VM_EXTRA_FREE_KB="$_v" ;;
            VM_WATERMARK_SCALE)    is_uint "$_v" && VM_WATERMARK_SCALE="$_v" ;;
            VM_STAT_INTERVAL)      is_uint "$_v" && VM_STAT_INTERVAL="$_v" ;;
            LMK_PROFILE)           LMK_PROFILE="$_v" ;;
            NET_CC)                NET_CC="$_v" ;;
            IO_SCHED)              IO_SCHED="$_v" ;;
            IO_READ_AHEAD_KB)      is_uint "$_v" && IO_READ_AHEAD_KB="$_v" ;;
            IO_NR_REQUESTS)        is_uint "$_v" && IO_NR_REQUESTS="$_v" ;;
            GPU_ENABLED)           case "$_v" in 0|1) GPU_ENABLED="$_v" ;; esac ;;
            GPU_MIN_KHZ)           is_uint "$_v" && GPU_MIN_KHZ="$_v" ;;
            GPU_MAX_KHZ)           is_uint "$_v" && GPU_MAX_KHZ="$_v" ;;
            REAPPLY_ON_BOOT)       case "$_v" in 0|1) REAPPLY_ON_BOOT="$_v" ;; esac ;;
        esac
    done < "$CONF_FILE"
}

save_config() {
    _tmp="${CONF_FILE}.tmp"
    cat > "$_tmp" <<EOF
PROFILE=${PROFILE}
ZRAM_SIZE_BYTES=${ZRAM_SIZE_BYTES}
ZRAM_ALGO=${ZRAM_ALGO}
ZRAM_MAX_STREAMS=${ZRAM_MAX_STREAMS}
VM_SWAPPINESS=${VM_SWAPPINESS}
VM_VFS_CACHE_PRESSURE=${VM_VFS_CACHE_PRESSURE}
VM_DIRTY_BYTES=${VM_DIRTY_BYTES}
VM_DIRTY_BG_BYTES=${VM_DIRTY_BG_BYTES}
VM_DIRTY_EXPIRE_CS=${VM_DIRTY_EXPIRE_CS}
VM_DIRTY_WRITEBACK_CS=${VM_DIRTY_WRITEBACK_CS}
VM_MIN_FREE_KB=${VM_MIN_FREE_KB}
VM_EXTRA_FREE_KB=${VM_EXTRA_FREE_KB}
VM_WATERMARK_SCALE=${VM_WATERMARK_SCALE}
VM_STAT_INTERVAL=${VM_STAT_INTERVAL}
LMK_PROFILE=${LMK_PROFILE}
NET_CC=${NET_CC}
IO_SCHED=${IO_SCHED}
IO_READ_AHEAD_KB=${IO_READ_AHEAD_KB}
IO_NR_REQUESTS=${IO_NR_REQUESTS}
GPU_ENABLED=${GPU_ENABLED}
GPU_MIN_KHZ=${GPU_MIN_KHZ}
GPU_MAX_KHZ=${GPU_MAX_KHZ}
REAPPLY_ON_BOOT=${REAPPLY_ON_BOOT}
EOF
    chmod 0600 "$_tmp"
    mv "$_tmp" "$CONF_FILE"
}

mark_reboot_needed() {
    _msg="$1"
    printf '1\n' > "$REBOOT_FLAG_FILE"
    if [ -f "$REBOOT_REASON_FILE" ]; then
        grep -Fxq "$_msg" "$REBOOT_REASON_FILE" 2>/dev/null || printf '%s\n' "$_msg" >> "$REBOOT_REASON_FILE"
    else
        printf '%s\n' "$_msg" > "$REBOOT_REASON_FILE"
    fi
}

clear_reboot_needed() {
    rm -f "$REBOOT_FLAG_FILE" "$REBOOT_REASON_FILE"
}

apply_profile_preset() {
    _p="$1"
    _old_gpu_en="$GPU_ENABLED"
    _old_reapply="$REAPPLY_ON_BOOT"
    case "$_p" in
        battery)
            PROFILE="battery"
            ZRAM_SIZE_BYTES="3221225472"
            ZRAM_ALGO="lz4"
            ZRAM_MAX_STREAMS="2"
            VM_SWAPPINESS="60"
            VM_VFS_CACHE_PRESSURE="50"
            VM_DIRTY_BYTES="50331648"
            VM_DIRTY_BG_BYTES="12582912"
            VM_DIRTY_EXPIRE_CS="2000"
            VM_DIRTY_WRITEBACK_CS="1000"
            VM_MIN_FREE_KB="10240"
            VM_EXTRA_FREE_KB="20480"
            VM_WATERMARK_SCALE="10"
            VM_STAT_INTERVAL="20"
            LMK_PROFILE="battery"
            NET_CC="bbr"
            IO_SCHED="bfq"
            IO_READ_AHEAD_KB="128"
            IO_NR_REQUESTS="64"
            ;;
        gaming)
            PROFILE="gaming"
            ZRAM_SIZE_BYTES="4294967296"
            ZRAM_ALGO="lz4"
            ZRAM_MAX_STREAMS="4"
            VM_SWAPPINESS="40"
            VM_VFS_CACHE_PRESSURE="80"
            VM_DIRTY_BYTES="100663296"
            VM_DIRTY_BG_BYTES="25165824"
            VM_DIRTY_EXPIRE_CS="1000"
            VM_DIRTY_WRITEBACK_CS="400"
            VM_MIN_FREE_KB="16384"
            VM_EXTRA_FREE_KB="32768"
            VM_WATERMARK_SCALE="25"
            VM_STAT_INTERVAL="10"
            LMK_PROFILE="gaming"
            NET_CC="bbr"
            IO_SCHED="mq-deadline"
            IO_READ_AHEAD_KB="256"
            IO_NR_REQUESTS="128"
            ;;
        *)
            PROFILE="daily"
            ZRAM_SIZE_BYTES="3221225472"
            ZRAM_ALGO="lz4"
            ZRAM_MAX_STREAMS="4"
            VM_SWAPPINESS="80"
            VM_VFS_CACHE_PRESSURE="60"
            VM_DIRTY_BYTES="67108864"
            VM_DIRTY_BG_BYTES="16777216"
            VM_DIRTY_EXPIRE_CS="1500"
            VM_DIRTY_WRITEBACK_CS="500"
            VM_MIN_FREE_KB="12288"
            VM_EXTRA_FREE_KB="24576"
            VM_WATERMARK_SCALE="15"
            VM_STAT_INTERVAL="15"
            LMK_PROFILE="daily"
            NET_CC="bbr"
            IO_SCHED="mq-deadline"
            IO_READ_AHEAD_KB="128"
            IO_NR_REQUESTS="64"
            ;;
    esac
    GPU_ENABLED="$_old_gpu_en"
    REAPPLY_ON_BOOT="$_old_reapply"

    # Compute sensible GPU preset freqs if backend exists
    detect_gpu
    if [ "$GPU_AVAIL_COUNT" -gt 0 ]; then
        _min_all="$(printf '%s\n' "$GPU_AVAIL_LIST" | head -n 1)"
        _max_all="$(printf '%s\n' "$GPU_AVAIL_LIST" | tail -n 1)"
        case "$PROFILE" in
            battery)
                GPU_MIN_KHZ="$_min_all"
                # ~70% ceiling for cool daily/battery usage
                _idx=$(( (GPU_AVAIL_COUNT * 7) / 10 ))
                [ "$_idx" -lt 1 ] && _idx=1
                GPU_MAX_KHZ="$(printf '%s\n' "$GPU_AVAIL_LIST" | sed -n "${_idx}p")"
                ;;
            gaming)
                _idx=$(( (GPU_AVAIL_COUNT * 4) / 10 ))
                [ "$_idx" -lt 1 ] && _idx=1
                GPU_MIN_KHZ="$(printf '%s\n' "$GPU_AVAIL_LIST" | sed -n "${_idx}p")"
                GPU_MAX_KHZ="$_max_all"
                ;;
            *)
                GPU_MIN_KHZ="$_min_all"
                GPU_MAX_KHZ="$_max_all"
                ;;
        esac
    fi
}

write_val() {
    _path="$1"
    _val="$2"
    _label="${3:-$_path}"
    if [ ! -e "$_path" ]; then
        log "[SKIP] $_label (missing)"
        SKIP_CNT=$((SKIP_CNT + 1))
        return 1
    fi
    if [ ! -w "$_path" ]; then
        log "[SKIP] $_label (read-only)"
        SKIP_CNT=$((SKIP_CNT + 1))
        return 1
    fi
    if printf '%s\n' "$_val" > "$_path" 2>/dev/null; then
        log "[OK]   $_label = $_val"
        OK_CNT=$((OK_CNT + 1))
        return 0
    fi
    log "[WARN] $_label rejected '$_val'"
    ERR_CNT=$((ERR_CNT + 1))
    return 1
}

find_resetprop() {
    for _bin in \
        "$(command -v resetprop 2>/dev/null)" \
        /data/adb/ksu/bin/resetprop \
        /data/adb/magisk/resetprop \
        /data/adb/ap/bin/resetprop
    do
        if [ -n "$_bin" ] && [ -x "$_bin" ]; then
            printf '%s\n' "$_bin"
            return 0
        fi
    done
    return 1
}

set_prop() {
    _rp="$1"
    _key="$2"
    _val="$3"
    if [ -n "$_rp" ] && "$_rp" -n "$_key" "$_val" 2>/dev/null; then
        log "[OK]   prop $_key = $_val"
        OK_CNT=$((OK_CNT + 1))
        return 0
    fi
    log "[SKIP] prop $_key"
    SKIP_CNT=$((SKIP_CNT + 1))
    return 1
}

lmk_targets() {
    case "$LMK_PROFILE" in
        battery)
            LMK_PARTIAL="100"
            LMK_COMPLETE="800"
            LMK_SWAP_LOW="15"
            LMK_THRASH="120"
            LMK_DECAY="10"
            ;;
        gaming)
            LMK_PARTIAL="50"
            LMK_COMPLETE="500"
            LMK_SWAP_LOW="25"
            LMK_THRASH="80"
            LMK_DECAY="15"
            ;;
        *)
            LMK_PARTIAL="70"
            LMK_COMPLETE="700"
            LMK_SWAP_LOW="20"
            LMK_THRASH="100"
            LMK_DECAY="10"
            ;;
    esac
}

pick_scheduler() {
    _avail="$1"
    _pref="$2"
    for _s in "$_pref" mq-deadline deadline bfq noop none; do
        [ -n "$_s" ] || continue
        if printf '%s\n' "$_avail" | tr ' ' '\n' | sed 's/\[//; s/\]//' | grep -Fxq "$_s"; then
            printf '%s\n' "$_s"
            return 0
        fi
    done
    return 1
}

detect_gpu() {
    GPU_BACKEND="none"
    GPU_DEV=""
    GPU_AVAIL_LIST=""
    GPU_AVAIL_COUNT=0
    GPU_CUR_KHZ=0

    # 1. Generic Mali / GPU devfreq node
    for _d in /sys/class/devfreq/*mali* /sys/class/devfreq/*gpu*; do
        [ -d "$_d" ] || continue
        if [ -r "$_d/available_frequencies" ] && { [ -e "$_d/max_freq" ] || [ -e "$_d/min_freq" ]; }; then
            GPU_BACKEND="devfreq"
            GPU_DEV="$_d"
            # devfreq reports Hz -> convert to kHz
            GPU_AVAIL_LIST="$(tr ' ' '\n' < "$_d/available_frequencies" 2>/dev/null | awk '/^[0-9]+$/{print ($1>10000000)?int($1/1000):$1}' | sort -nu)"
            GPU_AVAIL_COUNT="$(printf '%s\n' "$GPU_AVAIL_LIST" | sed '/^$/d' | wc -l | tr -d ' ')"
            if [ -r "$_d/cur_freq" ]; then
                _raw="$(cat "$_d/cur_freq" 2>/dev/null)"
                is_uint "$_raw" && GPU_CUR_KHZ="$(awk -v v="$_raw" 'BEGIN{print (v>10000000)?int(v/1000):v}')"
            fi
            return 0
        fi
    done

    # 2. MediaTek Helio G80 / MT6769 /proc/gpufreq interface
    if [ -r /proc/gpufreq/gpufreq_opp_dump ]; then
        GPU_BACKEND="mtk_gpufreq"
        GPU_DEV="/proc/gpufreq"
        GPU_AVAIL_LIST="$(awk '
            match($0, /freq[[:space:]]*[=:][[:space:]]*[0-9]+/) {
                s = substr($0, RSTART, RLENGTH)
                sub(/[^0-9]*/, "", s)
                if (s+0 >= 100000 && s+0 <= 1500000) print s+0
            }
        ' /proc/gpufreq/gpufreq_opp_dump 2>/dev/null | sort -nu)"
        GPU_AVAIL_COUNT="$(printf '%s\n' "$GPU_AVAIL_LIST" | sed '/^$/d' | wc -l | tr -d ' ')"
        if [ -r /proc/gpufreq/gpufreq_var_dump ]; then
            _c="$(awk 'match($0, /cur_freq[[:space:]]*[=:][[:space:]]*[0-9]+/){s=substr($0,RSTART,RLENGTH); sub(/[^0-9]*/,"",s); print s+0; exit}' /proc/gpufreq/gpufreq_var_dump 2>/dev/null)"
            is_uint "$_c" && GPU_CUR_KHZ="$_c"
        elif [ -r /proc/gpufreq/gpufreq_opp_freq ]; then
            _c="$(awk '/[0-9]+/{for(i=1;i<=NF;i++) if($i~/^[0-9]+$/ && $i>=100000){print $i; exit}}' /proc/gpufreq/gpufreq_opp_freq 2>/dev/null)"
            is_uint "$_c" && GPU_CUR_KHZ="$_c"
        fi
        return 0
    fi
}

# ---- Subsystem Appliers ----

apply_zram() {
    # Returns: 0 = applied/already ok, 2 = deferred (needs reboot), 1 = skipped/err
    if [ ! -e /sys/block/zram0 ] || [ ! -b /dev/block/zram0 ]; then
        log "[SKIP] zram0 not present"
        SKIP_CNT=$((SKIP_CNT + 1))
        return 1
    fi

    _ret=0
    _curr_sz="$(cat /sys/block/zram0/disksize 2>/dev/null)"
    _curr_algo="$(bracket_val /sys/block/zram0/comp_algorithm)"
    _active=0
    grep -q '/dev/block/zram0' /proc/swaps 2>/dev/null && _active=1

    _target_algo="$ZRAM_ALGO"
    _algo_ok=0
    if [ -r /sys/block/zram0/comp_algorithm ]; then
        _avail="$(cat /sys/block/zram0/comp_algorithm 2>/dev/null)"
        if printf '%s\n' "$_avail" | tr ' ' '\n' | sed 's/\[//; s/\]//' | grep -Fxq "$_target_algo"; then
            _algo_ok=1
        else
            for _fb in lz4 lz4hc zstd lzo-rle lzo; do
                if printf '%s\n' "$_avail" | tr ' ' '\n' | sed 's/\[//; s/\]//' | grep -Fxq "$_fb"; then
                    _target_algo="$_fb"
                    _algo_ok=1
                    break
                fi
            done
        fi
    fi

    if [ "$_active" -eq 1 ] && [ "$_curr_sz" = "$ZRAM_SIZE_BYTES" ] && { [ "$_curr_algo" = "$_target_algo" ] || [ "$_algo_ok" -eq 0 ]; }; then
        write_val /sys/block/zram0/max_comp_streams "$ZRAM_MAX_STREAMS" "zram0.max_comp_streams" >/dev/null 2>&1 || true
        log "[OK]   zram0 already active (${_curr_algo}, ${_curr_sz} B)"
        OK_CNT=$((OK_CNT + 1))
    else
        # Avoid swapoff crash if active swap usage >= 70% of MemAvailable
        _safe=1
        if [ "$_active" -eq 1 ]; then
            _swap_used="$(awk '/^SwapTotal:/{t=$2} /^SwapFree:/{f=$2} END{print (t>0)?(t-f):0}' /proc/meminfo 2>/dev/null)"
            _mem_avail="$(awk '/^MemAvailable:/{print $2}' /proc/meminfo 2>/dev/null)"
            if is_uint "$_swap_used" && [ "$_swap_used" -gt 0 ]; then
                if ! is_uint "$_mem_avail" || [ "$_mem_avail" -le 0 ] || [ $((_swap_used * 100)) -ge $((_mem_avail * 70)) ]; then
                    _safe=0
                fi
            fi
        fi

        if [ "$_safe" -eq 1 ]; then
            [ "$_active" -eq 1 ] && swapoff /dev/block/zram0 2>/dev/null
            [ -w /sys/block/zram0/reset ] && printf '1\n' > /sys/block/zram0/reset 2>/dev/null
            # Algorithm MUST be set after reset and before disksize
            [ "$_algo_ok" -eq 1 ] && write_val /sys/block/zram0/comp_algorithm "$_target_algo" "zram0.comp_algorithm"
            write_val /sys/block/zram0/max_comp_streams "$ZRAM_MAX_STREAMS" "zram0.max_comp_streams"
            if write_val /sys/block/zram0/disksize "$ZRAM_SIZE_BYTES" "zram0.disksize"; then
                if mkswap /dev/block/zram0 >/dev/null 2>&1; then
                    if swapon -p 32767 /dev/block/zram0 >/dev/null 2>&1 || swapon /dev/block/zram0 >/dev/null 2>&1; then
                        log "[OK]   zram0 swap enabled (priority 32767)"
                        OK_CNT=$((OK_CNT + 1))
                    else
                        log "[WARN] zram0 swapon failed"
                        ERR_CNT=$((ERR_CNT + 1))
                        _ret=1
                    fi
                else
                    log "[WARN] zram0 mkswap failed"
                    ERR_CNT=$((ERR_CNT + 1))
                    _ret=1
                fi
            fi
        else
            log "[WARN] zram0 resize deferred (high swap usage vs MemAvailable) — reboot required"
            mark_reboot_needed "ZRAM resize/compressor change (swap usage too high for live swapoff)"
            _ret=2
        fi
    fi

    write_val /sys/block/zram0/queue/read_ahead_kb 0 "zram0.read_ahead_kb"
    write_val /sys/block/zram0/queue/iostats 0 "zram0.iostats"
    write_val /sys/block/zram0/queue/add_random 0 "zram0.add_random"
    write_val /sys/block/zram0/queue/nomerges 2 "zram0.nomerges"
    return "$_ret"
}

apply_vm() {
    write_val /proc/sys/vm/swappiness "$VM_SWAPPINESS" "vm.swappiness"
    write_val /proc/sys/vm/vfs_cache_pressure "$VM_VFS_CACHE_PRESSURE" "vm.vfs_cache_pressure"
    write_val /proc/sys/vm/page-cluster 0 "vm.page-cluster"

    # Byte mode auto-zeroes dirty_ratio & dirty_background_ratio; never write ratio=0 afterward
    write_val /proc/sys/vm/dirty_bytes "$VM_DIRTY_BYTES" "vm.dirty_bytes"
    write_val /proc/sys/vm/dirty_background_bytes "$VM_DIRTY_BG_BYTES" "vm.dirty_background_bytes"
    write_val /proc/sys/vm/dirty_expire_centisecs "$VM_DIRTY_EXPIRE_CS" "vm.dirty_expire_centisecs"
    write_val /proc/sys/vm/dirty_writeback_centisecs "$VM_DIRTY_WRITEBACK_CS" "vm.dirty_writeback_centisecs"
    write_val /proc/sys/vm/dirtytime_expire_seconds 43200 "vm.dirtytime_expire_seconds"

    write_val /proc/sys/vm/stat_interval "$VM_STAT_INTERVAL" "vm.stat_interval"
    write_val /proc/sys/vm/min_free_kbytes "$VM_MIN_FREE_KB" "vm.min_free_kbytes"
    write_val /proc/sys/vm/extra_free_kbytes "$VM_EXTRA_FREE_KB" "vm.extra_free_kbytes"
    write_val /proc/sys/vm/watermark_scale_factor "$VM_WATERMARK_SCALE" "vm.watermark_scale_factor"
    write_val /proc/sys/vm/compact_unevictable_allowed 0 "vm.compact_unevictable_allowed"
    write_val /proc/sys/vm/oom_dump_tasks 0 "vm.oom_dump_tasks"
}

apply_net() {
    _avail_cc="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null)"
    if printf '%s\n' "$_avail_cc" | tr ' ' '\n' | grep -Fxq "$NET_CC"; then
        if [ "$NET_CC" = "bbr" ]; then
            if ! write_val /proc/sys/net/core/default_qdisc "fq" "net.core.default_qdisc"; then
                write_val /proc/sys/net/core/default_qdisc "fq_codel" "net.core.default_qdisc"
            fi
        fi
        write_val /proc/sys/net/ipv4/tcp_congestion_control "$NET_CC" "net.ipv4.tcp_congestion_control"
    else
        log "[SKIP] tcp_congestion_control '$NET_CC' not compiled in (has: ${_avail_cc:-none})"
        SKIP_CNT=$((SKIP_CNT + 1))
    fi

    write_val /proc/sys/net/ipv4/tcp_fastopen 3 "net.ipv4.tcp_fastopen"
    write_val /proc/sys/net/ipv4/tcp_mtu_probing 1 "net.ipv4.tcp_mtu_probing"
    write_val /proc/sys/net/ipv4/tcp_sack 1 "net.ipv4.tcp_sack"
    write_val /proc/sys/net/ipv4/tcp_dsack 1 "net.ipv4.tcp_dsack"
    write_val /proc/sys/net/ipv4/tcp_timestamps 1 "net.ipv4.tcp_timestamps"
    write_val /proc/sys/net/ipv4/tcp_window_scaling 1 "net.ipv4.tcp_window_scaling"
    write_val /proc/sys/net/ipv4/tcp_slow_start_after_idle 0 "net.ipv4.tcp_slow_start_after_idle"
    write_val /proc/sys/net/ipv4/tcp_fin_timeout 15 "net.ipv4.tcp_fin_timeout"
    write_val /proc/sys/net/ipv4/tcp_keepalive_time 600 "net.ipv4.tcp_keepalive_time"
    write_val /proc/sys/net/ipv4/tcp_keepalive_intvl 60 "net.ipv4.tcp_keepalive_intvl"
    write_val /proc/sys/net/ipv4/tcp_keepalive_probes 5 "net.ipv4.tcp_keepalive_probes"
    write_val /proc/sys/net/ipv4/tcp_notsent_lowat 16384 "net.ipv4.tcp_notsent_lowat"
    write_val /proc/sys/net/ipv4/tcp_tw_reuse 1 "net.ipv4.tcp_tw_reuse"
    write_val /proc/sys/net/ipv4/tcp_ecn 2 "net.ipv4.tcp_ecn"
    write_val /proc/sys/net/ipv4/tcp_no_metrics_save 1 "net.ipv4.tcp_no_metrics_save"
    write_val /proc/sys/net/core/rmem_max 4194304 "net.core.rmem_max"
    write_val /proc/sys/net/core/wmem_max 4194304 "net.core.wmem_max"
    write_val /proc/sys/net/core/netdev_max_backlog 4096 "net.core.netdev_max_backlog"
    write_val /proc/sys/net/ipv4/tcp_rmem "4096 131072 4194304" "net.ipv4.tcp_rmem"
    write_val /proc/sys/net/ipv4/tcp_wmem "4096 65536 4194304" "net.ipv4.tcp_wmem"
}

apply_io() {
    if [ -d /sys/block/mmcblk0/queue ]; then
        _q="/sys/block/mmcblk0/queue"
        if [ -r "$_q/scheduler" ]; then
            _ts="$(pick_scheduler "$(cat "$_q/scheduler" 2>/dev/null)" "$IO_SCHED")"
            [ -n "$_ts" ] && write_val "$_q/scheduler" "$_ts" "mmcblk0.scheduler"
        fi
        write_val "$_q/read_ahead_kb" "$IO_READ_AHEAD_KB" "mmcblk0.read_ahead_kb"
        write_val "$_q/nr_requests" "$IO_NR_REQUESTS" "mmcblk0.nr_requests"
        write_val "$_q/rq_affinity" 1 "mmcblk0.rq_affinity"
        write_val "$_q/iostats" 0 "mmcblk0.iostats"
        write_val "$_q/add_random" 0 "mmcblk0.add_random"
        write_val "$_q/rotational" 0 "mmcblk0.rotational"
        write_val "$_q/nomerges" 0 "mmcblk0.nomerges"
    fi

    _dm_cnt=0
    for _dm in /sys/block/dm-*/queue; do
        [ -d "$_dm" ] || continue
        [ -w "$_dm/read_ahead_kb" ] && printf '%s\n' "$IO_READ_AHEAD_KB" > "$_dm/read_ahead_kb" 2>/dev/null
        [ -w "$_dm/iostats" ] && printf '0\n' > "$_dm/iostats" 2>/dev/null
        [ -w "$_dm/add_random" ] && printf '0\n' > "$_dm/add_random" 2>/dev/null
        [ -w "$_dm/nomerges" ] && printf '0\n' > "$_dm/nomerges" 2>/dev/null
        _dm_cnt=$((_dm_cnt + 1))
    done
    log "[OK]   dm-* queues tuned ($_dm_cnt device(s) @ ${IO_READ_AHEAD_KB}KB)"
}

apply_kernel_cpu() {
    # Thermal throttling & EAS remain enabled intentionally
    write_val /proc/sys/kernel/sched_autogroup_enabled 0 "kernel.sched_autogroup_enabled"
    write_val /proc/sys/kernel/timer_migration 0 "kernel.timer_migration"
    write_val /proc/sys/kernel/sched_migration_cost_ns 5000000 "kernel.sched_migration_cost_ns"
    write_val /proc/sys/kernel/panic_on_oops 0 "kernel.panic_on_oops"
    write_val /proc/sys/kernel/ftrace_dump_on_oops 0 "kernel.ftrace_dump_on_oops"
    write_val /proc/sys/kernel/printk "3 4 1 3" "kernel.printk"
    [ -e /proc/sys/kernel/nmi_watchdog ] && write_val /proc/sys/kernel/nmi_watchdog 0 "kernel.nmi_watchdog"
    [ -e /sys/kernel/tracing/tracing_on ] && write_val /sys/kernel/tracing/tracing_on 0 "tracing_on"
    [ -e /sys/module/printk/parameters/console_suspend ] && write_val /sys/module/printk/parameters/console_suspend "Y" "console_suspend"
    [ -e /sys/module/lowmemorykiller/parameters/debug_level ] && write_val /sys/module/lowmemorykiller/parameters/debug_level 0 "lmk.debug_level"

    case "$PROFILE" in
        battery) _b_up=10000; _b_dn=1000;  _l_up=2000; _l_dn=4000  ;;
        gaming)  _b_up=500;   _b_dn=15000; _l_up=500;  _l_dn=15000 ;;
        *)       _b_up=4000;  _b_dn=2000;  _l_up=1000; _l_dn=10000 ;;
    esac

    for _pol in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -d "$_pol" ] || continue
        _gov="$(cat "$_pol/scaling_governor" 2>/dev/null)"
        [ "$_gov" = "schedutil" ] && [ -d "$_pol/schedutil" ] || continue
        _maxf="$(cat "$_pol/cpuinfo_max_freq" 2>/dev/null)"
        _pname="${_pol##*/}"
        if is_uint "$_maxf" && [ "$_maxf" -ge 1900000 ]; then
            write_val "$_pol/schedutil/up_rate_limit_us" "$_b_up" "${_pname}.up_rate_limit_us"
            write_val "$_pol/schedutil/down_rate_limit_us" "$_b_dn" "${_pname}.down_rate_limit_us"
        else
            write_val "$_pol/schedutil/up_rate_limit_us" "$_l_up" "${_pname}.up_rate_limit_us"
            write_val "$_pol/schedutil/down_rate_limit_us" "$_l_dn" "${_pname}.down_rate_limit_us"
        fi
    done
}

apply_lmk() {
    if [ ! -r /proc/pressure/memory ]; then
        log "[SKIP] ro.lmk.* PSI (/proc/pressure/memory absent)"
        SKIP_CNT=$((SKIP_CNT + 1))
        return 1
    fi
    _rp="$(find_resetprop)"
    if [ -z "$_rp" ]; then
        log "[SKIP] ro.lmk.* PSI (resetprop not found)"
        SKIP_CNT=$((SKIP_CNT + 1))
        return 1
    fi
    lmk_targets
    set_prop "$_rp" ro.lmk.use_psi "true"
    set_prop "$_rp" ro.lmk.psi_partial_stall_ms "$LMK_PARTIAL"
    set_prop "$_rp" ro.lmk.psi_complete_stall_ms "$LMK_COMPLETE"
    set_prop "$_rp" ro.lmk.swap_free_low_percentage "$LMK_SWAP_LOW"
    set_prop "$_rp" ro.lmk.thrashing_limit "$LMK_THRASH"
    set_prop "$_rp" ro.lmk.thrashing_limit_decay "$LMK_DECAY"
    set_prop "$_rp" ro.lmk.kill_heaviest_task "true"
    return 0
}

apply_gpu() {
    detect_gpu
    if [ "$GPU_ENABLED" != "1" ]; then
        # Only release a lock if WE previously applied it (avoids fighting other GPU modules)
        if [ -f "$GPU_OWNED_FILE" ]; then
            if [ "$GPU_BACKEND" = "mtk_gpufreq" ] && [ -w /proc/gpufreq/gpufreq_opp_freq ]; then
                printf '0\n' > /proc/gpufreq/gpufreq_opp_freq 2>/dev/null
                [ -w /proc/gpufreq/gpufreq_opp_max_freq ] && printf '0\n' > /proc/gpufreq/gpufreq_opp_max_freq 2>/dev/null
                [ -w /proc/gpufreq/gpufreq_opp_min_freq ] && printf '0\n' > /proc/gpufreq/gpufreq_opp_min_freq 2>/dev/null
            elif [ "$GPU_BACKEND" = "devfreq" ] && [ "$GPU_AVAIL_COUNT" -gt 0 ]; then
                _dmin="$(printf '%s\n' "$GPU_AVAIL_LIST" | head -n 1)"
                _dmax="$(printf '%s\n' "$GPU_AVAIL_LIST" | tail -n 1)"
                _sample="$(cat "$GPU_DEV/available_frequencies" 2>/dev/null | awk '{print $1}')"
                if is_uint "$_sample" && [ "$_sample" -gt 10000000 ]; then
                    _dmin=$((_dmin * 1000)); _dmax=$((_dmax * 1000))
                fi
                [ -w "$GPU_DEV/min_freq" ] && printf '%s\n' "$_dmin" > "$GPU_DEV/min_freq" 2>/dev/null
                [ -w "$GPU_DEV/max_freq" ] && printf '%s\n' "$_dmax" > "$GPU_DEV/max_freq" 2>/dev/null
            fi
            rm -f "$GPU_OWNED_FILE"
            log "[OK]   GPU control disabled — released SAM-A325x_optimizer GPU lock"
        else
            log "[SKIP] GPU control disabled (untouched to avoid module conflicts)"
        fi
        return 0
    fi

    if [ "$GPU_BACKEND" = "none" ] || [ "$GPU_AVAIL_COUNT" -eq 0 ]; then
        log "[SKIP] GPU frequency nodes unsupported"
        SKIP_CNT=$((SKIP_CNT + 1))
        return 1
    fi

    _min_all="$(printf '%s\n' "$GPU_AVAIL_LIST" | head -n 1)"
    _max_all="$(printf '%s\n' "$GPU_AVAIL_LIST" | tail -n 1)"
    _t_min="$GPU_MIN_KHZ"
    _t_max="$GPU_MAX_KHZ"
    { ! is_uint "$_t_min" || [ "$_t_min" -lt "$_min_all" ] || [ "$_t_min" -gt "$_max_all" ]; } && _t_min="$_min_all"
    { ! is_uint "$_t_max" || [ "$_t_max" -lt "$_min_all" ] || [ "$_t_max" -gt "$_max_all" ]; } && _t_max="$_max_all"
    [ "$_t_min" -gt "$_t_max" ] && _t_min="$_t_max"

    if [ "$GPU_BACKEND" = "devfreq" ]; then
        _sample="$(cat "$GPU_DEV/available_frequencies" 2>/dev/null | awk '{print $1}')"
        _w_min="$_t_min"; _w_max="$_t_max"
        if is_uint "$_sample" && [ "$_sample" -gt 10000000 ]; then
            _w_min=$((_t_min * 1000)); _w_max=$((_t_max * 1000))
        fi
        write_val "$GPU_DEV/max_freq" "$_w_max" "gpu.max_freq"
        write_val "$GPU_DEV/min_freq" "$_w_min" "gpu.min_freq"
        printf '1\n' > "$GPU_OWNED_FILE"
        return 0
    fi

    # MediaTek /proc/gpufreq backend
    _applied=0
    if [ -w /proc/gpufreq/gpufreq_opp_max_freq ] || [ -w /proc/gpufreq/gpufreq_opp_min_freq ]; then
        write_val /proc/gpufreq/gpufreq_opp_max_freq "$_t_max" "gpufreq.max_freq" && _applied=1
        write_val /proc/gpufreq/gpufreq_opp_min_freq "$_t_min" "gpufreq.min_freq" && _applied=1
    elif [ -w /proc/gpufreq/gpufreq_opp_freq ]; then
        # Standard MTK 4.14 gpufreq_opp_freq fixes one OPP; 0 keeps dynamic DVFS
        if [ "$_t_min" = "$_t_max" ]; then
            write_val /proc/gpufreq/gpufreq_opp_freq "$_t_max" "gpufreq.fixed_freq" && _applied=1
        else
            write_val /proc/gpufreq/gpufreq_opp_freq "0" "gpufreq.dynamic_dvfs" && _applied=1
        fi
    fi

    # GED DVFS margin tuning (gentle on Battery, aggressive on Gaming)
    if [ -w /sys/kernel/ged/hal/dvfs_margin_value ]; then
        case "$PROFILE" in
            battery) _mg=50 ;;
            gaming)  _mg=130 ;;
            *)       _mg=90 ;;
        esac
        write_val /sys/kernel/ged/hal/dvfs_margin_value "$_mg" "ged.dvfs_margin_value" && _applied=1
    fi
    [ "$_applied" -eq 1 ] && printf '1\n' > "$GPU_OWNED_FILE"
    return 0
}

# ---- Live Verification Engine (Read-Only) ----

check_val() {
    _lbl="$1"; _path="$2"; _exp="$3"; _mode="${4:-plain}"
    if [ ! -r "$_path" ]; then
        printf '  [SKIP]  %-28s (unavailable)\n' "$_lbl"
        SKIP_CNT=$((SKIP_CNT + 1))
        return
    fi
    if [ "$_mode" = "bracket" ]; then
        _act="$(bracket_val "$_path")"
    else
        _act="$(norm "$(cat "$_path" 2>/dev/null)")"
    fi
    _exp_n="$(norm "$_exp")"
    if [ "$_act" = "$_exp_n" ]; then
        printf '  [OK]    %-28s = %s\n' "$_lbl" "$_act"
        OK_CNT=$((OK_CNT + 1))
    else
        printf '  [DRIFT] %-28s = %s (want: %s)\n' "$_lbl" "${_act:-empty}" "$_exp_n"
        DRIFT_CNT=$((DRIFT_CNT + 1))
    fi
}

check_prop() {
    _k="$1"; _exp="$2"
    _act="$(getprop "$_k" 2>/dev/null)"
    if [ -z "$_act" ]; then
        printf '  [SKIP]  %-28s (unset)\n' "$_k"
        SKIP_CNT=$((SKIP_CNT + 1))
    elif [ "$_act" = "$_exp" ]; then
        printf '  [OK]    %-28s = %s\n' "$_k" "$_act"
        OK_CNT=$((OK_CNT + 1))
    else
        printf '  [DRIFT] %-28s = %s (want: %s)\n' "$_k" "$_act" "$_exp"
        DRIFT_CNT=$((DRIFT_CNT + 1))
    fi
}

run_verify() {
    load_config
    lmk_targets
    OK_CNT=0; DRIFT_CNT=0; SKIP_CNT=0

    echo "=========================================="
    echo "  SAM-A325x_optimizer :: Live Status"
    echo "=========================================="
    echo "Profile : $(printf '%s' "$PROFILE" | tr 'a-z' 'A-Z')  |  LMK: $LMK_PROFILE"
    echo "Kernel  : $(uname -r 2>/dev/null)"
    [ "$GPU_ENABLED" = "1" ] && echo "GPU Mod : ENABLED (${GPU_MIN_KHZ}-${GPU_MAX_KHZ} kHz)" || echo "GPU Mod : DISABLED (conflict-safe)"

    _cb="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)"
    _lb="$(cat "$BOOT_ID_FILE" 2>/dev/null)"
    if [ -n "$_cb" ] && [ "$_cb" = "$_lb" ]; then
        echo "Boot    : [OK] post-fs-data ran this boot"
    else
        echo "Boot    : [WARN] Not run on this boot yet (reboot!)"
    fi
    [ -f "$REBOOT_FLAG_FILE" ] && echo "Reboot  : [PENDING] $(tr '\n' '; ' < "$REBOOT_REASON_FILE" 2>/dev/null)"

    awk '
        /^MemTotal:/     { mt=$2 }
        /^MemAvailable:/ { ma=$2 }
        /^SwapTotal:/    { st=$2 }
        /^SwapFree:/     { sf=$2 }
        END {
            printf "RAM     : %.2f GiB avail / %.2f GiB total\n", ma/1048576, mt/1048576
            printf "Swap    : %.2f GiB used  / %.2f GiB total\n", (st-sf)/1048576, st/1048576
        }
    ' /proc/meminfo 2>/dev/null

    echo "------------------------------------------"
    echo "[1] ZRAM"
    if [ -e /sys/block/zram0 ]; then
        if grep -q '/dev/block/zram0' /proc/swaps 2>/dev/null; then
            printf '  [OK]    %-28s = active\n' "zram0.swap"
            OK_CNT=$((OK_CNT + 1))
        else
            printf '  [DRIFT] %-28s = inactive\n' "zram0.swap"
            DRIFT_CNT=$((DRIFT_CNT + 1))
        fi
        check_val "zram0.disksize"         /sys/block/zram0/disksize            "$ZRAM_SIZE_BYTES"
        check_val "zram0.comp_algorithm"   /sys/block/zram0/comp_algorithm      "$ZRAM_ALGO" bracket
        check_val "zram0.max_comp_streams" /sys/block/zram0/max_comp_streams    "$ZRAM_MAX_STREAMS"
        check_val "zram0.read_ahead_kb"    /sys/block/zram0/queue/read_ahead_kb 0
        check_val "zram0.iostats"          /sys/block/zram0/queue/iostats       0
    else
        echo "  [SKIP]  zram0 node not found"
        SKIP_CNT=$((SKIP_CNT + 1))
    fi

    echo "------------------------------------------"
    echo "[2] Virtual Memory"
    check_val "vm.swappiness"                /proc/sys/vm/swappiness                  "$VM_SWAPPINESS"
    check_val "vm.vfs_cache_pressure"        /proc/sys/vm/vfs_cache_pressure          "$VM_VFS_CACHE_PRESSURE"
    check_val "vm.page-cluster"              /proc/sys/vm/page-cluster                0
    check_val "vm.dirty_ratio"               /proc/sys/vm/dirty_ratio                 0
    check_val "vm.dirty_background_ratio"    /proc/sys/vm/dirty_background_ratio      0
    check_val "vm.dirty_bytes"               /proc/sys/vm/dirty_bytes                 "$VM_DIRTY_BYTES"
    check_val "vm.dirty_background_bytes"    /proc/sys/vm/dirty_background_bytes      "$VM_DIRTY_BG_BYTES"
    check_val "vm.dirty_expire_centisecs"    /proc/sys/vm/dirty_expire_centisecs      "$VM_DIRTY_EXPIRE_CS"
    check_val "vm.dirty_writeback_centisecs" /proc/sys/vm/dirty_writeback_centisecs   "$VM_DIRTY_WRITEBACK_CS"
    check_val "vm.stat_interval"             /proc/sys/vm/stat_interval               "$VM_STAT_INTERVAL"
    check_val "vm.min_free_kbytes"           /proc/sys/vm/min_free_kbytes             "$VM_MIN_FREE_KB"
    check_val "vm.extra_free_kbytes"         /proc/sys/vm/extra_free_kbytes           "$VM_EXTRA_FREE_KB"
    check_val "vm.watermark_scale_factor"    /proc/sys/vm/watermark_scale_factor      "$VM_WATERMARK_SCALE"
    check_val "vm.compact_unevictable"       /proc/sys/vm/compact_unevictable_allowed 0
    check_val "vm.oom_dump_tasks"            /proc/sys/vm/oom_dump_tasks              0

    echo "------------------------------------------"
    echo "[3] Network"
    check_val "net.tcp_congestion"    /proc/sys/net/ipv4/tcp_congestion_control "$NET_CC"
    _qd="$(norm "$(cat /proc/sys/net/core/default_qdisc 2>/dev/null)")"
    if [ "$_qd" = "fq" ] || [ "$_qd" = "fq_codel" ]; then
        printf '  [OK]    %-28s = %s\n' "net.default_qdisc" "$_qd"
        OK_CNT=$((OK_CNT + 1))
    else
        printf '  [DRIFT] %-28s = %s (want: fq)\n' "net.default_qdisc" "${_qd:-empty}"
        DRIFT_CNT=$((DRIFT_CNT + 1))
    fi
    check_val "net.tcp_fastopen"      /proc/sys/net/ipv4/tcp_fastopen           3
    check_val "net.tcp_mtu_probing"   /proc/sys/net/ipv4/tcp_mtu_probing        1
    check_val "net.tcp_slow_start_id" /proc/sys/net/ipv4/tcp_slow_start_after_idle 0
    check_val "net.tcp_tw_reuse"      /proc/sys/net/ipv4/tcp_tw_reuse           1
    check_val "net.rmem_max"          /proc/sys/net/core/rmem_max               4194304
    check_val "net.wmem_max"          /proc/sys/net/core/wmem_max               4194304

    echo "------------------------------------------"
    echo "[4] Storage / I/O (eMMC 5.1 + EROFS)"
    if [ -d /sys/block/mmcblk0/queue ]; then
        _q="/sys/block/mmcblk0/queue"
        _es="$(pick_scheduler "$(cat "$_q/scheduler" 2>/dev/null)" "$IO_SCHED")"
        [ -n "$_es" ] && check_val "mmcblk0.scheduler" "$_q/scheduler" "$_es" bracket
        check_val "mmcblk0.read_ahead_kb" "$_q/read_ahead_kb" "$IO_READ_AHEAD_KB"
        check_val "mmcblk0.nr_requests"   "$_q/nr_requests"   "$IO_NR_REQUESTS"
        check_val "mmcblk0.iostats"       "$_q/iostats"       0
        check_val "mmcblk0.rotational"    "$_q/rotational"    0
    else
        echo "  [SKIP]  mmcblk0 queue not found"
        SKIP_CNT=$((SKIP_CNT + 1))
    fi
    _dmt=0; _dmo=0
    for _dm in /sys/block/dm-*/queue; do
        [ -d "$_dm" ] && [ -r "$_dm/read_ahead_kb" ] || continue
        _dmt=$((_dmt + 1))
        [ "$(cat "$_dm/read_ahead_kb" 2>/dev/null)" = "$IO_READ_AHEAD_KB" ] && _dmo=$((_dmo + 1))
    done
    if [ "$_dmt" -gt 0 ]; then
        if [ "$_dmo" -eq "$_dmt" ]; then
            printf '  [OK]    %-28s = %d/%d @ %sKB\n' "dm-*.read_ahead_kb" "$_dmo" "$_dmt" "$IO_READ_AHEAD_KB"
            OK_CNT=$((OK_CNT + 1))
        else
            printf '  [DRIFT] %-28s = %d/%d @ %sKB\n' "dm-*.read_ahead_kb" "$_dmo" "$_dmt" "$IO_READ_AHEAD_KB"
            DRIFT_CNT=$((DRIFT_CNT + 1))
        fi
    fi

    echo "------------------------------------------"
    echo "[5] Kernel / CPU / LMKD / GPU"
    check_val "sched_autogroup"       /proc/sys/kernel/sched_autogroup_enabled 0
    check_val "timer_migration"       /proc/sys/kernel/timer_migration         0
    check_val "sched_migration_cost"  /proc/sys/kernel/sched_migration_cost_ns 5000000
    check_val "panic_on_oops"         /proc/sys/kernel/panic_on_oops           0
    [ -r /sys/kernel/tracing/tracing_on ] && check_val "tracing_on" /sys/kernel/tracing/tracing_on 0
    if [ -r /proc/pressure/memory ]; then
        check_prop ro.lmk.use_psi "true"
        check_prop ro.lmk.psi_partial_stall_ms "$LMK_PARTIAL"
        check_prop ro.lmk.psi_complete_stall_ms "$LMK_COMPLETE"
        check_prop ro.lmk.swap_free_low_percentage "$LMK_SWAP_LOW"
        check_prop ro.lmk.thrashing_limit "$LMK_THRASH"
    fi
    detect_gpu
    if [ "$GPU_ENABLED" = "1" ] && [ "$GPU_BACKEND" != "none" ]; then
        echo "  [INFO]  GPU backend=$GPU_BACKEND cur=${GPU_CUR_KHZ} kHz target=${GPU_MIN_KHZ}-${GPU_MAX_KHZ} kHz"
    else
        echo "  [SKIP]  GPU managed externally (switch OFF or unsupported)"
    fi

    echo "=========================================="
    if [ "$DRIFT_CNT" -eq 0 ]; then
        echo "RESULT: ACTIVE (${OK_CNT} OK | 0 DRIFT | ${SKIP_CNT} SKIP)"
    else
        echo "RESULT: PARTIAL (${OK_CNT} OK | ${DRIFT_CNT} DRIFT | ${SKIP_CNT} SKIP)"
        echo "Tip   : Enable post-boot drift guard in WebUI or run:"
        echo "        sh /data/adb/modules/SAM-A325x_optimizer/common.sh reapply"
    fi
    echo "Log   : $LOG_FILE"
    echo "=========================================="
}

acquire_lock() {
    _i=0
    while ! mkdir "$LOCK_FILE" 2>/dev/null; do
        _i=$((_i + 1))
        [ "$_i" -ge 15 ] && { rm -rf "$LOCK_FILE"; mkdir "$LOCK_FILE" 2>/dev/null || break; }
        sleep 1 2>/dev/null || break
    done
}

release_lock() {
    rmdir "$LOCK_FILE" 2>/dev/null || true
}

# ---- Entrypoint ----
case "$1" in
    boot)
        load_config
        : > "$LOG_FILE"; chmod 0600 "$LOG_FILE"
        log "=== SAM-A325x_optimizer :: post-fs-data ($PROFILE) ==="
        log "Time   : $(date 2>/dev/null)"
        log "Kernel : $(uname -r 2>/dev/null)"
        [ -r /proc/sys/kernel/random/boot_id ] && cat /proc/sys/kernel/random/boot_id > "$BOOT_ID_FILE"
        clear_reboot_needed
        apply_zram
        apply_vm
        apply_net
        apply_io
        apply_kernel_cpu
        apply_lmk
        apply_gpu
        log "=== Summary: ${OK_CNT} OK | ${SKIP_CNT} SKIP | ${ERR_CNT} WARN ==="
        ;;
    reapply)
        acquire_lock
        load_config
        log "=== SAM-A325x_optimizer :: reapply ($PROFILE) ==="
        apply_zram
        apply_vm
        apply_net
        apply_io
        apply_kernel_cpu
        apply_gpu
        log "=== Reapply Summary: ${OK_CNT} OK | ${SKIP_CNT} SKIP | ${ERR_CNT} WARN ==="
        release_lock
        ;;
    apply_live)
        acquire_lock
        load_config
        log "=== SAM-A325x_optimizer :: apply_live ($PROFILE) ==="
        apply_zram; _zr=$?
        apply_vm
        apply_net
        apply_io
        apply_kernel_cpu
        apply_gpu
        release_lock
        exit "$_zr"
        ;;
    apply_zram)
        acquire_lock; load_config; apply_zram; _zr=$?; release_lock; exit "$_zr"
        ;;
    apply_vm)
        acquire_lock; load_config; apply_vm; release_lock
        ;;
    apply_lmk)
        acquire_lock; load_config; apply_lmk; mark_reboot_needed "LMKD memory pressure profile changed to $LMK_PROFILE"; release_lock
        ;;
    apply_io)
        acquire_lock; load_config; apply_io; release_lock
        ;;
    apply_net)
        acquire_lock; load_config; apply_net; release_lock
        ;;
    apply_gpu)
        acquire_lock; load_config; apply_gpu; release_lock
        ;;
    verify)
        run_verify
        ;;
    *)
        # Sourced mode: leave functions available without running
        :
        ;;
esac
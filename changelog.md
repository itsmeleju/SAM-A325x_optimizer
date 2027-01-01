## v1.0.0
- Initial release tailored for Samsung Galaxy A32 4G (SM-A325x, MT6769 Helio G80, 6GB RAM, 128GB eMMC 5.1 / EROFS)
- Added Daily, Battery, and Gaming profiles with auto-tuned LZ4 ZRAM, VM dirty/writeback, VFS cache pressure, and LMKD PSI memory pressure
- Added BBR TCP congestion control + fq/fq_codel pacing and mobile-tuned TCP buffers
- Added eMMC 5.1 (`mmcblk0`) and read-only EROFS (`dm-*`) queue optimization
- All kernel/Android tweaks execute early in `post-fs-data.sh` with optional post-boot drift guard (`service.sh`)
- Added `action.sh` read-only live status verifier (`[OK]` / `[DRIFT]` / `[SKIP]`)
- Added lightweight WebUI with animations, live polling, conflict-safe GPU min/max toggle, live-vs-reboot toast alerts, and GitHub update checker
- Fixed `customize.sh` model warning with interactive Volume Up (continue) / Volume Down (exit) prompt for spoofed or ported ROMs (e.g., A34x)
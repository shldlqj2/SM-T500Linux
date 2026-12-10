# SM-T500 (`gta4l`) Linux 7.2 Kernel Audit, Optimization & Build Report

## 1. Build Provenance & Artifacts

| Property | Value |
| :--- | :--- |
| Target Hardware | Samsung Galaxy Tab A7 10.4 (2020) `SM-T500` (`gta4lwifi`), Snapdragon 662 / SM6115 (4x A73 + 4x A53), 3GB LPDDR4X (~2.77 GiB usable), 32GB eMMC |
| Target Unit Panel / Board | `msm_drm.dsi_display0=qcom,mdss_dsi_hx83102e_lide_hsd_video:`, `board_id=P85943DA1` |
| Kernel Source Ref | `origin/gta4l-7.2-clean` |
| Kernel Source Commit | `65019bffbcb96e497606da579731c984b4d053d0` |
| Kernel Release (`uname -r`) | `7.2.0-debian-gta4l` |
| Cross-Compiler | `aarch64-linux-gnu-gcc (Ubuntu 11.4.0-1ubuntu1~22.04.3) 11.4.0` (WSL2 Ubuntu, native ext4 `/root/sm-t500-build`) |
| Base Config | `pmaports-gta4l/linux-postmarketos-qcom-sm6115/config-postmarketos-qcom-sm6115.aarch64` |
| Config Fragment | `debian-gta4l/kernel/debian-gta4l.fragment` |
| Resolved Config | `debian-gta4l/kernel/config-debian-gta4l-7.2.aarch64` |
| Applied Source Patches | `debian-gta4l/kernel/patches/0001-Input-himax-hx83102e-spi-support-1K-header-firmware-.patch` |
| Build Script | `debian-gta4l/scripts/build-kernel.sh` |

### Published Artifacts (`debian-gta4l/out/kernel/`)

| File | Bytes | Human Size | SHA256 |
| :--- | ---: | ---: | :--- |
| `Image.gz` | `12,844,709` | 12.25 MiB | `cbf312369fe3847fc4bf84f56efe8d137b12013e51392b8828f156f9fa912513` |
| `sm6115-samsung-gta4l.dtb` | `71,377` | 69.70 KiB | `b5e8c5fa46c56775ba8b5b09f96d819e13e034962dc526d5155e7e95f8ed93b1` |
| `modules.tar.gz` | `4,216,374` | 4.02 MiB | `8e13724e3027265d3cd2b56dd3538e53c9a0e122dad84fc75ee108cdc24ac04f` |
| `kernel.release` | `19` | 19 B | `e2b0ede0cc328bfb709758e2fdffa18bb86da5ce35b4f7f64a1e49f47f3ce73e` |

- **96 MiB `boot` Partition Budget**: `100,663,296` bytes total. `Image.gz` consumes `12,844,709` bytes (**12.76%**), leaving **87,818,587 bytes (83.75 MiB)** of headroom for U-Boot, initramfs, and DTB.
- **Uncompressed Image**: `31,913,992` bytes (`Linux kernel ARM64 boot executable Image, little-endian, 4K pages`).
- **Modules Archive**: 279 stripped `.ko` modules (`15,006,904` bytes / 14.31 MiB uncompressed), 0 `build`/`source` symlinks (excluded cleanly via `tar --exclude='*/build' --exclude='*/source'`).
- **Compiler Warning Check**: Zero warnings in `himax-hx83102e-spi.c`, `panel-samsung-gta4l.c`, `pmi632-chg-wdog.c`, `qcom_qg.c`, and `snd-soc-fs18xx.c`.

---

## 2. Source & Driver Audit (`hx83102e_lide_hsd_video`, `P85943DA1`)

### 2.1 `drivers/gpu/drm/panel/panel-samsung-gta4l.c` & `gta4l-panels.h`
- **Command-line matching (`gta4l_detect`)**: Searches `/chosen/bootargs` for `dsi_display0=qcom,mdss_dsi_`, extracting the token up to `:` or space. For our ABL bootargs `msm_drm.dsi_display0=qcom,mdss_dsi_hx83102e_lide_hsd_video:`, this yields `"hx83102e_lide_hsd_video"`, which matches `gta4l_panels[]` exactly.
- **Timings & DSI configuration** (cross-checked byte-for-byte against our tablet's `stock-dtbo.img-1416ed.dtb`):
  - Active resolution: `1200x2000` @ `60 Hz`, 4 DSI lanes, `MIPI_DSI_FMT_RGB888` (`bpc = 8`).
  - Porches/sync: `hfp=24`, `hsw=24`, `hbp=24` (`htotal=1272`); `vfp=228`, `vsw=4`, `vbp=10` (`vtotal=2242`); pixel clock `171,109 kHz`.
  - Physical dimensions: `135 mm x 226 mm`.
  - DSI mode flags: `MIPI_DSI_MODE_VIDEO | MIPI_DSI_MODE_LPM | MIPI_DSI_CLOCK_NON_CONTINUOUS` (`hs_clk=0`, `eot=1` so EoT packets stay enabled, `on_lp=1`, `off_lp=1`).
- **Power & reset sequence**:
  - `vddio-supply` maps to `&panel_vcc` (`tlmm 71 GPIO_ACTIVE_HIGH`, fed by `&pm6125_l9a`, `regulator-boot-on`, `regulator-always-on`) so ABL-enabled LAB/IBB rails are never undercut.
  - `reset-gpios` maps to `<&tlmm 81 GPIO_ACTIVE_LOW>`. `hx83102e_lide_hsd_video_rst = { 1, 5, 0, 2, 1, 55 }` drives line HIGH 5 ms -> LOW 2 ms -> HIGH 55 ms, matching stock `qcom,mdss-dsi-reset-sequence`.
  - `ctx->panel.prepare_prev_first = true` ensures the Qualcomm DSI host prepares before DCS init commands execute.
- **Backlight control**:
  - `bl_be = 1` (matches stock `qcom,mdss-dsi-bl-inverted-dbv`), `bl_min = 45` (`0x2d`), `bl_max = 4095` (`0xfff`).
  - `gta4l_bl_update_status()` sends DCS `0x51` big-endian (`mipi_dsi_dcs_set_display_brightness_large()`) in HS mode.
  - Although `hx83102e_lide_hsd_video_on` sets `0x53 0x2c` (BCTRL/DD/BL) and `0xc9` (PWM) without an explicit `0x51`, `drm_panel_enable()` (`drivers/gpu/drm/drm_panel.c:265`) unconditionally calls `backlight_enable(panel->backlight)` even when `funcs->enable == NULL`, writing initial brightness `512`.
- **Verdict**: **No kernel patch required.** Minor userspace note: `bl_min = 45` is not clamped in `gta4l_bl_update_status()`, so userspace brightness tools should enforce a non-zero floor of `>= 45` (about 1.1% of 4095).

### 2.2 `drivers/input/touchscreen/himax-hx83102e-spi.c` — CRITICAL BUG FOUND & PATCHED

#### Confirmed Bug: 1 KiB Header (`HX_1K_HEADER`) Firmware Rejection
Auditing `himax-hx83102e-spi.c` directly against all 8 Samsung `Himax_firmware_*.bin` binaries in `debian-gta4l/firmware/lib/firmware/` uncovered a **blocking firmware-parsing bug affecting our exact panel (`hx83102e_lide_hsd_video`)** (plus `djn_jdi` and `tianma_tianma`):

- `hx_find_panel()` parses `mdss_dsi_hx83102` -> `"hx83102e_lide_hsd_video"`, and `hx_fw_name_for_panel()` resolves `"Himax_firmware_lide_hsd.bin"` cleanly.
- However, the 8 Samsung 128 KiB (`0x20000`) Himax firmware binaries split into **two distinct binary container formats**:

| Firmware File | Format | 1K Header Magic (`[14]=0x87`, sum=0) | Partition Table Offset | `num` | Main Code (`sram, len, @off`) | Main HW/SW CRC32 | DSRAM Config Block |
| :--- | :--- | :---: | :---: | :---: | :--- | :---: | :--- |
| `Himax_firmware_lide_hsd.bin` **(our unit)** | **1K Header** (`2021-01-04`, `"HX83102-E"`, `"Leed-hsd"`) | Yes | `0x10400` (`0x10000` is all `0x00`!) | `6` | `0x20000000, 0x10000, @0x400` | `0x00000000` | `0x10007000`, `0x410` B, CRC `0xeabe6523` |
| `Himax_firmware_djn_jdi.bin` | **1K Header** (`2022-04-28`) | Yes | `0x10400` | `6` | `0x20000000, 0x10000, @0x400` | `0x00000000` | `0x10007000`, `0x410` B, CRC `0xeabe6523` |
| `Himax_firmware_tianma_tianma.bin` | **1K Header** (`2021-04-29`) | Yes | `0x10400` | `6` | `0x20000000, 0x10000, @0x400` | `0x00000000` | `0x10007000`, `0x410` B, CRC `0xeabe6523` |
| `Himax_firmware_hlt_auo.bin` | Legacy (no 1K header) | No | `0x10000` | `1` | `0x20000000, 0x10000, @0x0` | `0x00000000` | none |
| `Himax_firmware_inx_fhd.bin` | Legacy | No | `0x10000` | `1` | `0x20000000, 0x10000, @0x0` | `0x00000000` | none |
| `Himax_firmware_txd_auo.bin` | Legacy | No | `0x10000` | `1` | `0x20000000, 0x10000, @0x0` | `0x00000000` | none |
| `Himax_firmware_txd_auo_al.bin` | Legacy | No | `0x10000` | `1` | `0x20000000, 0x10000, @0x0` | `0x00000000` | none |
| `Himax_firmware_txd_inx.bin` | Legacy | No | `0x10000` | `1` | `0x20000000, 0x10000, @0x0` | `0x00000000` | none |

- **Root Cause**: Unpatched `himax-hx83102e-spi.c` hardcoded `HX_FW_CFG_TABLE = 0x10000`. On `Himax_firmware_lide_hsd.bin`, offset `0x10000` is zero-padded (`table[12] == 0`), so `hx_fw_parse_partitions()` logged `"bad partition count 0"`, returned `-EINVAL`, and `hx_fw_work()` permanently aborted touch bring-up without retrying.
- **Verification of the Fix**: In the 1K header (`0x000..0x3ff`), 16-byte descriptors (`byte[14] == 0x87`, 8-bit sum of all 16 bytes `== 0`) map `0x00000a00` (`CFG_TABLE`) -> `0x10400`, `0x10000100` (`FW_VER`) -> `0x11405` (`8403`), and `0x10000600` (`CFG_VER`) -> `0x11500` (`0d06`). Parsing from `0x10400` yields:
  - Main code CRC-32C (`0x00400..0x10400`) = **`0x00000000`** (exact hardware zero-residue match).
  - Assembled 5-partition DSRAM config (`0x10007000`, `0x410` bytes) yields identical Castagnoli CRC residue **`0xeabe6523`** across all three distinct 1K-header firmwares (`lide_hsd`, `djn_jdi`, `tianma_tianma`).
- **Patch Applied**: `debian-gta4l/kernel/patches/0001-Input-himax-hx83102e-spi-support-1K-header-firmware-.patch`. Verified compiled cleanly into `himax-hx83102e-spi.ko` (29,272 bytes, zero warnings, `vermagic=7.2.0-debian-gta4l SMP preempt mod_unload aarch64`).

#### SPI / GPIO / Reset / IRQ Audit
- **SPI Transfer Size**: `HX_AHB_CHUNK = 0x10000` (`HX_TX_BUF_LEN = 65542` bytes, DMA-safe `devm_kmalloc`). Verified `drivers/spi/spi-geni-qcom.c:1118` sets `spi->max_dma_len = 0xffff0` (~1 MiB), so 64 KiB AHB writes fit with ample margin.
- **SPI Mode**: `himax-hx83102e-spi.c` configures `SPI_MODE_3` (`CPOL=1, CPHA=1`), matching standard Himax `hxchipset` SPI probe behavior. *(Bring-up diagnostic note: stock DTBO `himax_ts@0` lists `spi-cpha` only, i.e., `SPI_MODE_1`; if `hx_identify_chip()` ever reports garbled IDs on hardware, test `SPI_MODE_1`.)*
- **Reset & Panel Follower**: `touchscreen@0` omits `reset-gpios`, so `himax-hx83102e-spi.c` uses `drm_panel_follower` (`hx_panel_prepared` schedules firmware download 100 ms after panel reset on `tlmm 81`) plus SPI software reset (`hx_system_reset()`).
- **IRQ Trigger**: DTS `touchscreen@0` specifies `IRQ_TYPE_EDGE_RISING` on `tlmm 80` (for Novatek), while `himax-hx83102e-spi.c` explicitly overrides this with `IRQF_TRIGGER_FALLING | IRQF_ONESHOT | IRQF_NO_AUTOEN`, which Linux's `__setup_irq()` applies cleanly.

#### Coordinate Orientation (CRITICAL for Phase 3 udev)
- `himax-hx83102e-spi.c` reports raw `0..1199` (X) and `0..1999` (Y) via `touchscreen_report_pos(ts->input, &ts->prop, x, y, true)` with **no inversion or axis swap** in the driver or DTS.
- Inspecting our tablet's `stock-dtbo.img-1416ed.dtb` proves **BOTH `qcom,mdss_dsi_hx83102e_lide_hsd_video` AND `qcom,mdss_dsi_nt36523_lide_hsd_video` set `qcom,mdss-dsi-panel-orientation = "180"`** (while mainline `panel@0` uses `rotation = <270>` without flipping 180° in the panel driver).
- Therefore, **`Himax HX83102E Touchscreen` requires the EXACT same 180° `LIBINPUT_CALIBRATION_MATRIX` udev rule as `Novatek NT36523 Touchscreen`** (which `pmaports-gta4l/device-samsung-gta4l/90-gta4l-touch.rules` omitted because only Novatek had been hardware-tested).

### 2.3 `arch/arm64/boot/dts/qcom/sm6115-samsung-gta4l.dts` Audit
All major SM-T500 subsystems are properly wired and verified in the compiled `sm6115-samsung-gta4l.dtb`:
- **Display & Touch**: `&mdss_dsi0/panel@0` (`samsung,gta4l-panel`, `rotation = <270>`), `&spi0/touchscreen@0` (`novatek,nt36523-spi`, `himax,hx83102e-spi`, `focaltech,ft8201-spi`, `tlmm 80`, `panel = <&panel>`), plus disabled `&soc/spi@4a80000/{himax_ts@0,novatek@0,focaltech@0}` dummy nodes required so Samsung's ABL LinuxLoader does not halt in Download Mode.
- **GPU & Video**: `&gpu` (Adreno 610 + `qcom/sm6115/Samsung/gta4l/a610_zap.mbn`), `&venus` (`qcom/sm6115/Samsung/gta4l/venus.mbn`, H.264/HEVC decode; VP9/encode intentionally disabled by commit `65019bffb` for Samsung 6.0.49 firmware stability).
- **Wireless**: `&wifi` (WCN3990 via `ath10k_snoc`), `&uart3/bluetooth` (`qcom,wcn3988-bt`, 3.2 Mbps, `swctrl-gpios = <&tlmm 87>`).
- **Audio**: Four FourSemi FS18xx speaker amps on `&i2c1` (`0x34..0x37`, `PRIMARY_MI2S_RX`), WCD9370 headset codec (`&wcd937x`, `tlmm 92` reset, 2.4 V micbias + 2.2 V headset threshold) wired to LPASS RX/TX/VA macros and SoundWire `swr0`/`swr1`.
- **Battery & Charging**: `&pmi632_qg` (`qcom,pmi632-qgauge` + 56-point 7040 mAh OCV table), plus `pmi632-chg-wdog` (built-in, binds via `of_machine_is_compatible("samsung,gta4l")` + SPMI `qcom,pmi632` USID 2, pets watchdog every 20 s and raises DCP/float wall-charger ICL to 1.5 A).
- **USB OTG / Peripheral Dual-Role**: `&usb` + `&usb_dwc3` (`usb-role-switch`, `maximum-speed = "high-speed"`) paired with `&pmi632_typec` (`power-role = "dual"`, `data-role = "dual"`, `pd-disable`) and `&pmi632_vbus` (500 mA–1500 mA OTG boost).
- **ADSP / FastRPC**: `&remoteproc_adsp` (`adsp.mbn`, with `fastrpc` compute CBs in `sm6115.dtsi`), `&remoteproc_cdsp` (`cdsp.mbn`), `&remoteproc_mpss` (`modem.mbn`).
- **Verdict**: **No DTS patch required.**

---

## 3. Kernel Configuration Optimizations

All changes are maintained declaratively in `debian-gta4l/kernel/debian-gta4l.fragment` and merged onto `config-postmarketos-qcom-sm6115.aarch64` via `scripts/kconfig/merge_config.sh -m` + `make olddefconfig`.

| Area | Change (`pmOS base` -> `Debian gta4l`) | Rationale |
| :--- | :--- | :--- |
| Kernel Release | `-postmarketos-qcom-sm6115` -> `-debian-gta4l` (`LOCALVERSION_AUTO=n`) | Clean, deterministic `7.2.0-debian-gta4l` release string |
| 3GB RAM Page Reclaim | `LRU_GEN=n` -> `LRU_GEN=y`, `LRU_GEN_ENABLED=y` | Enables Multi-Gen LRU (MGLRU) by default; dramatically cuts kswapd thrashing and Wayland frame drops on 2.77 GiB RAM |
| 3GB RAM THP Policy | `TRANSPARENT_HUGEPAGE_ALWAYS=y` -> `TRANSPARENT_HUGEPAGE_MADVISE=y` | Prevents 2 MiB THP RSS bloat & compaction stalls on 3GB RAM while allowing opt-in `MADV_HUGEPAGE` |
| ZRAM Swap | Preserved `ZRAM=m`, `ZRAM_BACKEND_ZSTD=y`, `ZRAM_BACKEND_LZ4=y`, `ZRAM_DEF_COMP_ZSTD=y`; added `ZRAM_WRITEBACK=y` | High-ratio `zstd` or low-latency `lz4` selectable at runtime |
| UI & Power (SM6115) | Asserted `PREEMPT=y`, `CPU_FREQ_DEFAULT_GOV_SCHEDUTIL=y`, `ENERGY_MODEL=y`, `CPU_IDLE=y`, `SUSPEND=y`, `HZ_250=y`, `NO_HZ_IDLE=y`, `HID/UHID/INPUT_UINPUT=y` | Low-latency 60 fps Labwc Wayland interactivity + big.LITTLE EAS efficiency + `wvkbd`/`ydotool`/BT HID support |
| 32GB eMMC & USB Storage | Asserted `MQ_IOSCHED_DEADLINE=y`, `BLK_DEV_LOOP=y`; enabled `IOSCHED_BFQ=m`, `BFQ_GROUP_IOSCHED=y`, `NLS_UTF8=y`, `NTFS3_FS=m`, `USB_UAS=m` | Interactive eMMC I/O fairness via BFQ + UTF-8/exFAT/NTFS3/UAS support for USB-C OTG storage |
| USB Gadget (`172.16.42.1`) | Asserted `USB_DWC3_DUAL_ROLE=y`, `USB_GADGET=y`, `USB_CONFIGFS=y`, `USB_CONFIGFS_RNDIS=y`, `USB_CONFIGFS_NCM=y`, `USB_CONFIGFS_ECM=y` | Out-of-the-box Windows (RNDIS) and Linux/macOS (NCM/ECM) rescue USB Ethernet |
| Docker Legacy iptables | Enabled `NETFILTER_XTABLES_LEGACY=y`, `IP_NF_IPTABLES_LEGACY=m`, `IP_NF_{FILTER,NAT,TARGET_MASQUERADE,TARGET_REDIRECT,MANGLE,RAW}=m` (+ IPv6 equivalents) | Required in Linux 7.2 (where `IP_NF_*` depends on `NETFILTER_XTABLES_LEGACY`) for 100% Docker `check-config.sh` pass & legacy compatibility |
| Docker/Podman nftables & BPF | Added `NF_TABLES_BRIDGE=m`, `NFT_{REDIR,FIB_INET,HASH,SOCKET,TPROXY}=m`, `NETFILTER_XT_MATCH_{BPF,STATE,LIMIT,RECENT}=m`, `NET_CLS_BPF=m`, `NET_ACT_BPF=m` | Full Debian 13 `iptables-nft`, `nftables`, Podman `netavark`, and BPF traffic filtering support |
| Docker Swarm Encrypted Overlay | Enabled `XFRM_USER=m`, `INET_ESP=m`, `CRYPTO_SEQIV=m`; asserted `CRYPTO_AEAD=y`, `CRYPTO_GCM=y`, `CRYPTO_GHASH_ARM64_CE=y` | IPsec ESP encrypted overlay networks with ARMv8 Crypto Extensions GHASH |
| Debian 13 AppArmor | Enabled `SECURITY_APPARMOR=y`, added `apparmor` to `CONFIG_LSM` | Native Debian 13 + Docker `docker-default` AppArmor profile support |
| Module Hygiene | Asserted `MODULE_COMPRESS=n`; preserved `=m` for `TOUCHSCREEN_HIMAX_HX83102E_SPI`, `ATH10K_SNOC`, `QCOM_Q6V5_PAS`, `QCOM_FASTRPC`, `VIDEO_QCOM_VENUS`, `SND_SOC_FS18XX`, `SND_SOC_WCD937X` | Uncompressed modules for seamless Debian `initramfs-tools`/`kmod`; firmware-dependent drivers load after rootfs `/lib/firmware` mounts |

---

## 4. Automated Config Verification Results (95/95 PASS)

Executed against `debian-gta4l/kernel/config-debian-gta4l-7.2.aarch64`:

- **Docker Mandatory ("Generally Necessary")**: **32 / 32 PASS**
  - `NAMESPACES=y`, `NET_NS=y`, `PID_NS=y`, `IPC_NS=y`, `UTS_NS=y`, `CGROUPS=y`, `CGROUP_CPUACCT=y`, `CGROUP_DEVICE=y`, `CGROUP_FREEZER=y`, `CGROUP_SCHED=y`, `CPUSETS=y`, `MEMCG=y`, `KEYS=y`, `VETH=y`, `BRIDGE=y`, `BRIDGE_NETFILTER=y`, `IP_NF_IPTABLES=y`, `IP_NF_IPTABLES_LEGACY=m`, `IP_NF_FILTER=m`, `IP_NF_NAT=m`, `IP_NF_TARGET_MASQUERADE=m`, `NF_NAT=y`, `NF_CONNTRACK=y`, `NETFILTER_XT_MATCH_ADDRTYPE=y`, `NETFILTER_XT_MATCH_CONNTRACK=y`, `NETFILTER_XT_MATCH_IPVS=y`, `NETFILTER_XT_MARK=y`, `POSIX_MQUEUE=y`, `CGROUP_BPF=y`, `NF_TABLES=m`, `NFT_NAT=m`, `NFT_MASQ=m`, `NFT_COMPAT=m`, `OVERLAY_FS=y`.
- **Docker Optional / Strongly Recommended**: **All PASS**
  - `USER_NS=y`, `SECCOMP=y`, `SECCOMP_FILTER=y`, `CGROUP_PIDS=y`, `BLK_CGROUP=y`, `BLK_DEV_THROTTLING=y`, `CFS_BANDWIDTH=y`, `FAIR_GROUP_SCHED=y`, `CGROUP_PERF=y`, `CGROUP_HUGETLB=y`, `NET_CLS_CGROUP=y`, `CGROUP_NET_PRIO=y`, `IP_NF_TARGET_REDIRECT=m`, `IP_VS=y`, `IP_VS_NFCT=y`, `IP_VS_PROTO_TCP=y`, `IP_VS_PROTO_UDP=y`, `IP_VS_RR=y`, `SECURITY_APPARMOR=y`, `EXT4_FS_POSIX_ACL=y`, `EXT4_FS_SECURITY=y`, `VXLAN=y`, `BRIDGE_VLAN_FILTERING=y`, `CRYPTO_AEAD=y`, `CRYPTO_GCM=y`, `CRYPTO_SEQIV=m`, `CRYPTO_GHASH_ARM64_CE=y`, `XFRM=y`, `XFRM_USER=m`, `XFRM_ALGO=m`, `INET_ESP=m`, `NETFILTER_XT_MATCH_BPF=m`, `NET_CLS_BPF=m`, `NET_ACT_BPF=m`, `IPVLAN=y`, `MACVLAN=y`, `DUMMY=y`, `BPF_SYSCALL=y`.
  - *Linux 7.2 Kconfig Notes*: `CONFIG_MEMCG_SWAP` was removed in Linux 6.1+ (swap accounting is unconditionally enabled inside `CONFIG_MEMCG` when `CONFIG_SWAP=y`); standalone `CONFIG_CRYPTO_GHASH` was folded into `CRYPTO_GCM` in Linux 7.2, with ARM64 hardware GHASH provided by `CONFIG_CRYPTO_GHASH_ARM64_CE=y`.
- **Debian 13 / USB Gadget / 3GB RAM / SM6115 / Module Hygiene**: **All PASS** (0 failures across all 95 assertions).

---

## 5. Phase 3 (Debian 13 Rootfs + Labwc + Docker) Recommendations

1. **Touchscreen Calibration udev Rule (`/etc/udev/rules.d/90-gta4l-touch.rules`)**:
   Include `Himax HX83102E Touchscreen` alongside Novatek so touch coordinates align with the 180°-inverted panel mount:
   ```udev
   ACTION=="add|change", KERNEL=="event*", ATTRS{name}=="Himax HX83102E Touchscreen", ENV{LIBINPUT_CALIBRATION_MATRIX}="-1 0 1 0 -1 1"
   ACTION=="add|change", KERNEL=="event*", ATTRS{name}=="Novatek NT36523 Touchscreen", ENV{LIBINPUT_CALIBRATION_MATRIX}="-1 0 1 0 -1 1"
   ```
   *(Verify in Labwc that wlroots applies DRM `panel_orientation=RIGHT_UP` (`rotation=<270>`) automatically on top of this matrix; adjust if Labwc output transform differs.)*
2. **Firmware Placement**: Ensure `/lib/firmware/Himax_firmware_lide_hsd.bin`, `/lib/firmware/fs1801.fsm`, and `/lib/firmware/qcom/sm6115/Samsung/gta4l/{a610_zap,adsp,cdsp,modem,venus}.*` are installed in the rootfs before `himax-hx83102e-spi` / `qcom_q6v5_pas` / `ath10k_snoc` probe.
3. **Backlight Minimum Floor**: Clamp non-zero screen brightness to `>= 45` (out of `4095`, matching `bl_min = 45`) in brightness controls/keybindings so dimming never blanks the panel prematurely.
4. **3GB RAM ZRAM Tuning (`systemd-zram-generator`)**:
   Configure `zram0` at ~50–75% of RAM (e.g., `1536–2048 MiB`) with `compression-algorithm = zstd` (max capacity for Docker/browser) or `lz4` (lowest CPU latency), plus `vm.swappiness=100` and `vm.page-cluster=0` via `/etc/sysctl.d/90-gta4l-memory.conf`.
5. **eMMC I/O Scheduler udev Rule**:
   Optionally select `bfq` on eMMC (`/etc/udev/rules.d/60-gta4l-iosched.rules`) for smooth UI during heavy `apt`/`docker pull` writes:
   ```udev
   ACTION=="add|change", KERNEL=="mmcblk[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="bfq"
   ```
6. **USB Gadget Rescue SSH (`172.16.42.1`)**:
   Ensure `qcom_pmic_tcpm` loads early (or include in initramfs if pre-rootfs rescue is desired) and configure a ConfigFS composite gadget with `rndis.usb0` (Windows) or `ncm.usb0` (Linux/macOS) bound to `4e00000.usb`.
7. **Docker / Podman Runtime**:
   Debian 13 uses `iptables-nft` by default and both `nf_tables` and `iptable_*` legacy modules are present, along with `overlay2`, cgroups v2, `seccomp`, and `apparmor`. Limit container log sizes (`max-size: 10m`, `max-file: 3`) in `/etc/docker/daemon.json` to protect the 32GB eMMC.
8. **First Hardware Boot Diagnostic Note**:
   Check `dmesg | grep -iE 'panel|himax|touch|pmi632|dwc3'`. Expect `panel: hx83102e_lide_hsd_video`, `firmware Himax_firmware_lide_hsd.bin: 131072 bytes, partitioned layout`, `found HX83102E`, and `firmware version 8403, config version 0d06`. If `hx_identify_chip()` ever reports invalid chip IDs over SPI, test `SPI_MODE_1` (`spi-cpha`) as noted in Section 2.2.

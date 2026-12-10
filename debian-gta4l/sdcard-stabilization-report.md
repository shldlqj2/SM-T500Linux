# SM-T500 microSD stabilization — Phase 1

Candidate A is packaged for a Phase 2 hardware test. The 24,567,808-byte boot image leaves 76,095,488 bytes free in the boot partition. Phase 1 ran entirely on the host. Device boot, SDR104 stability, and live udev matching remain untested. The coordinator confirmed the user deferred Gate 0 to the SDR104 verification run. Phase 3 formatting still requires a full backup verification pass.

## Deliverables

| Path relative to debian-gta4l | Bytes | SHA-256 |
| --- | ---: | --- |
| `out/images/boot-sdcard-v1.img` | 24,567,808 | `e2f9633e4cc96057d7a74947d912e21128aa9c959b038386cbbe6bf48a7c75c1` |
| `out/images/gta4l-debian-boot-sdcard-v1.tar` | 24,576,000 | `5a783622e7419144ba89c9a7d3c43da2c1cecfe9f10a76716987d29422ef7da1` |
| `out/kernel-sdcard/sm6115-samsung-gta4l.dtb` | 71,824 | `0c651c6f9bf07d8bef0552e09ee9b9c145741afc7ebf37e29f8a0c07a4821081` |
| `kernel/patches/0004-arm64-dts-qcom-sm6115-samsung-gta4l-stabilize-sdhc2-microsd.patch` | 1,714 | `10dba1dbaa50c72beae381c69936443211e74ddf92a9ca38f3144b7bde99e169` |

## DTB build and packaging

Patches 0001 through 0003 passed reverse dry runs with zero fuzz in the existing WSL2 Ubuntu checkout. Patch 0004 passed git apply --check and applied. All four passed reverse dry runs on the resulting board tree. The DTB-only build retained kernel release `7.2.0-debian-gta4l-perf2`. The SPI bridge cell-count and dependent SPI register warnings also occur when decompiling the passthrough DTB. Source commit, build command, and patch hashes are in `out/kernel-sdcard/build-info.txt`.

The control replay used the published passthrough inputs, command line, and SOURCE_DATE_EPOCH=1796561964. Direct byte comparisons passed for both the Android image and Odin tar.

| Replay | Reference | SHA-256 of both files |
| --- | --- | --- |
| `boot-passthrough-replay.img` | `boot-passthrough.img` | `c895d4537bdd95fb373c076320318107479a20ca0a5f2b04aef5981734caca5b` |
| `passthrough-replay.tar` | `gta4l-debian-boot-passthrough.tar` | `ff91f823bc239ded46036f0fb91a71a1168d515802b0a6690fc9c0f3e25703f8` |

Both Android headers identify version 2, 4,096-byte pages and a FIT at offset 524,288. mkimage -l listed conf-1 with kernel-1, ramdisk-1 and fdt-1. All six extracted payloads matched their build inputs byte for byte and their FIT SHA-256 values. The candidate Odin tar contains a single regular boot.img matching the candidate image byte for byte.

## Protected files

| Path relative to debian-gta4l | SHA-256 before | SHA-256 after |
| --- | --- | --- |
| `kernel/config-debian-gta4l-7.2.aarch64` | `948c045687e8f71be8f18db9cc51b2ddc333077de052142d6168ae8037b29565` | `948c045687e8f71be8f18db9cc51b2ddc333077de052142d6168ae8037b29565` |
| `out/images/boot-passthrough.img` | `c895d4537bdd95fb373c076320318107479a20ca0a5f2b04aef5981734caca5b` | `c895d4537bdd95fb373c076320318107479a20ca0a5f2b04aef5981734caca5b` |
| `out/images/gta4l-debian-boot-passthrough.tar` | `ff91f823bc239ded46036f0fb91a71a1168d515802b0a6690fc9c0f3e25703f8` | `ff91f823bc239ded46036f0fb91a71a1168d515802b0a6690fc9c0f3e25703f8` |
| `out/images/initrd.img-7.2.0-debian-gta4l` | `947fe7e4fcfee2dd64b04d9f76146f59493c20ccd2f72464dce77b46db8a6ad5` | `947fe7e4fcfee2dd64b04d9f76146f59493c20ccd2f72464dce77b46db8a6ad5` |
| `out/kernel/Image.gz` | `3573182de8e73aceda47f6768ceef4c5009af0ef55c0be9cae2ba03cc9a1f135` | `3573182de8e73aceda47f6768ceef4c5009af0ef55c0be9cae2ba03cc9a1f135` |
| `out/kernel/build-info.txt` | `621ba52ce8b49a67cef059e10de80d6fafd152ac2fde0cf5ec575e5b3328183c` | `621ba52ce8b49a67cef059e10de80d6fafd152ac2fde0cf5ec575e5b3328183c` |
| `out/kernel/kernel.release` | `18b345ca6f859a97b812f9257ecf8cb1712d35afcdad6e3390b1c6a5dded1172` | `18b345ca6f859a97b812f9257ecf8cb1712d35afcdad6e3390b1c6a5dded1172` |
| `out/kernel/modules.tar.gz` | `013efb3df7097d8215ea42e19e696b91c9befe69c17531b52db246a994ca8629` | `013efb3df7097d8215ea42e19e696b91c9befe69c17531b52db246a994ca8629` |
| `out/kernel/sm6115-samsung-gta4l.dtb` | `baa2dd6c4319e92a2861566f05e5129f3b6e58531d973ba576064d2c8562264e` | `baa2dd6c4319e92a2861566f05e5129f3b6e58531d973ba576064d2c8562264e` |
| `out/kernel-passthrough/Image.gz` | `b322ef9a768ac7bd415b339580525c3b40bf8ad516f77f750c913dc10e72eee6` | `b322ef9a768ac7bd415b339580525c3b40bf8ad516f77f750c913dc10e72eee6` |
| `out/kernel-passthrough/build-info.txt` | `d3df6ddf6496da24110289dd850516bbdd18c31ab7b4a8fb8a7b327758e85553` | `d3df6ddf6496da24110289dd850516bbdd18c31ab7b4a8fb8a7b327758e85553` |
| `out/kernel-passthrough/kernel.release` | `18b345ca6f859a97b812f9257ecf8cb1712d35afcdad6e3390b1c6a5dded1172` | `18b345ca6f859a97b812f9257ecf8cb1712d35afcdad6e3390b1c6a5dded1172` |
| `out/kernel-passthrough/modules.tar.gz` | `526510c9e28dbf11b3b56cd7e1cf7b641caa6d3fb0de8c985863533f82d3d967` | `526510c9e28dbf11b3b56cd7e1cf7b641caa6d3fb0de8c985863533f82d3d967` |
| `out/kernel-passthrough/sm6115-samsung-gta4l.dtb` | `baa2dd6c4319e92a2861566f05e5129f3b6e58531d973ba576064d2c8562264e` | `baa2dd6c4319e92a2861566f05e5129f3b6e58531d973ba576064d2c8562264e` |

## FIT device-tree comparison

The decompiled FIT DTBs differ at L7, the active and sleep SDC2 data pins, and the SD host at mmc@4784000. The eMMC host at mmc@4744000 retains its previous configuration.

```diff
--- boot-passthrough.dts
+++ boot-sdcard-v1.dts
@@ -514,8 +514,9 @@
 					};
 
 					l7 {
-						regulator-min-microvolt = <0x124f80>;
-						regulator-max-microvolt = <0x13e5c0>;
+						regulator-min-microvolt = <0x132a40>;
+						regulator-max-microvolt = <0x132a40>;
+						regulator-always-on;
 					};
 
 					l8 {
@@ -1021,7 +1022,7 @@
 				data-pins {
 					pins = "sdc2_data";
 					bias-pull-up;
-					drive-strength = <0x0a>;
+					drive-strength = <0x10>;
 				};
 
 				cd-pins {
@@ -1050,7 +1051,7 @@
 				data-pins {
 					pins = "sdc2_data";
 					bias-pull-up;
-					drive-strength = <0x02>;
+					drive-strength = <0x04>;
 				};
 
 				cd-pins {
@@ -1896,6 +1897,8 @@
 			cd-gpios = <0x27 0x58 0x00>;
 			vmmc-supply = <0x4c>;
 			vqmmc-supply = <0x4d>;
+			no-sdio;
+			no-mmc;
 
 			opp-table {
 				compatible = "operating-points-v2";
```

## Phase 2 handoff

Enter U-Boot fastboot on the SM-T500. From the repository root, confirm the tablet appears in the device list, then flash the candidate boot partition.

```powershell
fastboot devices
fastboot flash boot debian-gta4l/out/images/boot-sdcard-v1.img
```

Wait for fastboot to report a successful write. Fully power off the tablet, disconnect external power, and keep the microSD inserted for the next power-on. A warm reboot can retain card signalling state on the always-on rails. After cold boot, verify L7 at 1.256 V and record mmc1/ios, error counters and kernel messages before the read tests. The previous boot-passthrough.img and its Odin tar remain available for rollback.

The repository overlay now selects the eMMC and microSD devices by their 4744000.mmc and 4784000.mmc parents respectively. Only the overlay was edited. Installing and verifying these rules on the live system is a separate device step.

Host verification files, including the exact packaging commands, FIT listings, both decompilations, and the replay image, are in `<HOST_SCRATCH>/sdcard-phase1`.

---

## Phase 2 live hardware verification (`boot-sdcard-v1.img`)

Flashed to `/dev/disk/by-partlabel/boot` (`/dev/mmcblk0p69`) with read-back SHA-256 verification (`e2f9633e4cc96057d7a74947d912e21128aa9c959b038386cbbe6bf48a7c75c1`), then booted with the `SC128` 128 GB microSDXC card installed.

- **Regulator state (`regulator_summary`)**:
  - `l7`: `enabled`, `1256 mV` (`min 1256 mV`, `max 1256 mV`, `use=1`)
  - `l5`: `enabled`, `1800 mV` (`UHS-I 1.8 V`)
  - `l22`: `enabled`, `2952 mV`
- **SD host negotiation (`mmc1/ios`)**:
  - `clock: 200000000 Hz`, `actual clock: 200000000 Hz`
  - `timing spec: 6 (sd uhs SDR104)`, `signal voltage: 1 (1.80 V)`, `bus width: 4 bits`, `power/control=auto`
- **Before vs After comparison**:
  - Pre-patch 200 MHz (`l7` off, `sdc2_data` 10 mA): aborted with `dd` I/O error at 30 MiB (**2.4 MB/s**, 25 `mmcblk1` I/O errors)
  - Pre-patch 50 MHz debugfs workaround: 200 MiB passed at **11.9 MB/s**, but full backup suffered **134 silent 512-byte sector bit-flip mismatches** (verified via `ffmpeg` JPEG decode errors on `DCIM/Camera/<sample-1>.jpg` and `<sample-2>.jpg`)
  - **Post-patch `boot-sdcard-v1.img` (200 MHz SDR104, `power/control=auto`)**:
    - 1 GiB `iflag=direct` read (`skip=1200 MiB`): **86.2 MB/s**, `err_stats` delta = **0** across all 14 categories, `dmesg` errors = **0**
    - Full 27.28 GiB (3,093 files) SHA-256 pass #1: **80.58 MiB/s** (`346.7s`), `Data CRC = 0`, `Command CRC = 0`, `Tuning = 0`, `Data Timeout = 2` (recovered), `dmesg` errors = **0**
    - 134-file repair (`7,198,837,972 B`) + Full 27.28 GiB (3,093 files) SHA-256 pass #2: **71.10 MiB/s** (`393.0s`), **3,093 / 3,093 matched**, 0 mismatches, 0 missing/extra, `29,296,746,358 B` exact match, **100% deterministic tablet hashes across both 27.28 GiB passes**, **`err_stats` delta = 0 across all 14 categories**
    - Verified backup manifest: `<BACKUP_DIR>/sm-t500-sdcard-clean-SHA256SUMS.txt` (SHA-256 `9991435dc9c92493284ec43e8c887587c9acdc744cabf052028b048fbb2d6e40`)
- **Regressions**: `systemctl --failed` = 0, `gta4l-charge status` passthrough `+0 mA` active, eMMC HS400ES (`mmcblk0`), Wi-Fi (`wlan0`) unchanged.

---

## Phase 3 `ext4` conversion & auto-mount

- Formatted by user with `mkfs.ext4 -L gta4l-sdcard -m 1 -i 65536 -E lazy_itable_init=0,lazy_journal_init=0 /dev/mmcblk1p1`
- New `ext4` UUID: `a2318a66-1705-4ef8-b07c-363dd3b23f1d` (119 GiB total, **117 GiB available**)
- `/etc/fstab` entry (original backed up at `/etc/fstab.bak-pre-sdcard`):
  ```fstab
  UUID=a2318a66-1705-4ef8-b07c-363dd3b23f1d /mnt/sdcard ext4 defaults,noatime,lazytime,commit=5,errors=remount-ro,nofail,x-systemd.device-timeout=10s 0 2
  ```
- Mounted `/mnt/sdcard` (`rw,noatime,lazytime,errors=remount-ro`), owned by `debian:debian`, symlink `/home/debian/sdcard -> /mnt/sdcard`.
- Installed `/etc/udev/rules.d/60-gta4l-iosched.rules` (`4744000.mmc` / `4784000.mmc` explicit matching); verified `mmcblk0` and `mmcblk1` both active with `scheduler=[none]`, `read_ahead_kb=512`.
- `err_stats` delta across `mkfs.ext4` + mount = **0** across all 14 categories.
- Installed `f3` (`9.0-1`) and ran user write/read verification (`f3write --end-at=2 /mnt/sdcard && f3read --end-at=2 /mnt/sdcard`):
  - `Data OK: 2.00 GB (4,194,304 sectors)`, `Data LOST: 0`, `Corrupted: 0`, `Slightly changed: 0`, `Overwritten: 0`
  - `f3` throughput: `6.37 MB/s` write, `21.46 MB/s` read (CPU PRNG-bound; raw `dd iflag=direct` sequential read is `86.2 MB/s`)
  - `err_stats` delta across full 2 GiB write + read verification = **0** across all 14 categories
- Cold/warm reboot persistence verified: after `sudo reboot`, `/dev/mmcblk1p1` auto-mounted cleanly at `/mnt/sdcard` (`119G` total, `117G` available, `1%` used) in `df -h`.

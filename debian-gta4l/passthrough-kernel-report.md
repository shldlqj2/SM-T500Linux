# SM-T500 PMI632 passthrough kernel

The ARM64 build produced `7.2.0-debian-gta4l-perf2` for `gta4lwifi`. The Android boot image is 24,567,808 bytes, with 76,095,488 bytes of headroom against the 96 MiB boot partition. All three FIT payload SHA-256 checks passed. Track P3 owns handset flashing and live verification.

## Charging control

Patch `0003-power-supply-pmi632-chg-wdog-add-passthrough-control.patch` adds `wd_lock` and a default-enabled `charging_enabled` policy to `drivers/power/supply/pmi632-chg-wdog.c`. The control writes bit 0 of `CHGR_CHARGING_ENABLE_CMD` at `0x1042`. The previously observed board values were `CHGR_CHGR_CFG2 (0x1051) = 0x2c` and `USBIN_CMD_IL (0x1340) = 0x00`. With this configuration, clearing the charging bit stops battery charging while USB can power `VPH_PWR`. The watchdog remains on its 20-second pet cadence in both states.

The driver reapplies the disabled state when the PMIC attaches or when a 5-second poll detects that hardware set bit 0 again. Cable replug can set that bit. While the policy permits charging, the existing watchdog-bite recovery toggles charging off and back on after 100 ms when its original conditions hold. Passthrough suppresses that recovery.

| Userspace interface | Behavior |
| --- | --- |
| Sysfs | `/sys/module/pmi632_chg_wdog/parameters/charging_enabled`, mode `0644` |
| Read | `Y\n` when the command bit is set, or `N\n` when clear. Falls back to the last requested policy before attach or when a register read fails. |
| Write | `0`, `N` or `n` requests USB passthrough. `1`, `Y` or `y` requests battery charging. Parsing uses `kstrtobool()`. |
| Boot argument | `pmi632_chg_wdog.charging_enabled=0` requests passthrough as soon as the PMIC attaches. The packaged cmdline uses the default charging policy. |

The kernel exposes the hardware switch. Track P2's userspace policy owns the 50% battery resume threshold and 60% hold threshold. A write after PMIC attach returns a regmap error to userspace if the immediate register update fails. A request to disable charging remains in the policy and the worker retries if a later poll sees charging enabled.

## USB input-current correction

Track P3 observed `ICL_STATUS (0x1107)` drop from 3,000 mA at about 1.1 seconds after boot to `0x02` (100 mA) in both charging modes. The charger reported `APSD=0x28` (DCP and QC2), `0x1366=0x01`, `0x1370=0x1e`, `0x1342=0x00`, `0x1365=0x25` and `0x1506=0x00` (CC detached). The battery discharged at about 540 mA even when charging was enabled.

The revised driver clears the command override at `0x1342` and the override-after-APSD bit at `0x1365` when USB is unplugged, OTG is active, or APSD has no qualifying wall result. SDP and CDP take priority over any wall-charger flags, so the USB 2.0 port limit remains in effect. For DCP, FLOAT, OCP, QC2 and QC3, the driver programs `1500 mA` at `0x1370`, enables AICL, sets both override bits, and selects charging mode at `0x1366`. The SMB5 register definitions describe the BC1.2 defaults and current-limit controls. [SMB5 kernel driver patch](https://lists.openwall.net/linux-kernel/2026/08/11/2494)

The 5-second poll trusts a previously applied input limit only when charging mode is still selected and `ICL_STATUS` is at least 500 mA. Below that threshold, it reapplies the settings and writes the override command even if the command bit reads back as set. The driver also rechecks input current after a successful sysfs charging-state write under the same mutex. The status log records `ICL_STATUS (0x1107)`, `ICL_FINAL_STATUS (0x1109)` and `POWER_PATH_STATUS (0x110b)`.

A mock-regmap test exercised the driver function for the wall-charger classes, 100 mA retry, 500 mA cutoff, disconnect, OTG, SDP/CDP, incomplete APSD and failed setup. Track P3 will verify the register readback and battery current on the tablet.

## Cross-build verification

- WSL2 Ubuntu distribution. Shallow clone of `gta4l-7.2-clean` at `65019bffbcb96e497606da579731c984b4d053d0`.
- Forward and reverse `git apply --check` passed for all three patches and `git diff --check` passed. The PMI632 patch passed `checkpatch.pl` with zero errors and zero warnings.
- The existing `kernel/config-debian-gta4l-7.2.aarch64` remained byte-for-byte identical after `olddefconfig`. Its SHA-256 is `948c045687e8f71be8f18db9cc51b2ddc333077de052142d6168ae8037b29565`. It sets `CONFIG_CHARGER_PMI632_WDOG=y`, `CONFIG_MMC_SDHCI_MSM=y` and `CONFIG_LOCALVERSION="-debian-gta4l-perf2"`.
- Used `aarch64-linux-gnu-gcc (Ubuntu 11.4.0-1ubuntu1~22.04.3) 11.4.0`. The source checkout and separate output directory were on WSL ext4. `LOCALVERSION=` suppressed the SCM suffix while retaining the configured release name.
- `drivers/power/supply/pmi632-chg-wdog.o` built into `vmlinux` with zero driver warnings. The full build log contains 4 warning lines outside the PMI632 driver. The incremental `Image.gz` build is recorded in `/root/sm-t500-build/linux-out-passthrough/build-icl.log`. It recompiled the PMI632 driver without warnings. `Module.symvers` and `modules.order` retained their prior SHA-256 digests, so the existing 283-module archive was reused.
- The board DTB has `mmc-hs400-enhanced-strobe` and `supports-cqe` at `/soc@0/mmc@4744000`. It matches the DTB in the reference FIT byte for byte. The modules archive contains 283 modules and generated dependency metadata under `lib/modules/7.2.0-debian-gta4l-perf2/`. Modules were staged in a fresh directory, stripped with `--strip-debug`, and indexed with `depmod`. The staged module vermagic matched the release.

```bash
# Incremental ICL rebuild using the existing perf2 configuration
make O=/root/sm-t500-build/linux-out-passthrough ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- LOCALVERSION= -j6 Image.gz
```

Relevant `strings vmlinux` output

```text
pmi632_chg_wdog.charging_enabled
charging %s (passthrough %s)
wall charger (APSD 0x%02x) 1500 mA override with AICL: ICL_STATUS=0x%02x (%u mA) ICL_FINAL_STATUS=0x%02x POWER_PATH_STATUS=0x%02x
```

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `kernel/patches/0001-Input-himax-hx83102e-spi-support-1K-header-firmware-.patch` | 4,842 | `c481582ac58e7153973363eb5318dfec8a00739f780e14fe370c7978a7f8ce68` |
| `kernel/patches/0002-arm64-dts-qcom-sm6115-samsung-gta4l-enable-eMMC-HS40.patch` | 2,378 | `d03815f5c0080986cf23b7a4b3cc5b4f47c3f87067f83de542cec2567561402d` |
| `kernel/patches/0003-power-supply-pmi632-chg-wdog-add-passthrough-control.patch` | 10,494 | `0931cd722d75bd0e1ce7f5246140cbc2a0e6ecb6fa035403b7bbf5c14621ee49` |

## Boot packaging

The packaging command reproduced the existing `boot-perf-v2.img` and its Odin tar byte for byte with the original FIT kernel and DTB. The new build reuses that image's complete cmdline, FIT timestamp, U-Boot payload, U-Boot DTB and initramfs. The initramfs has module metadata under `7.2.0-debian-gta4l` and contains zero loadable module binaries. The new kernel has the eMMC host, EXT4 and PMI632 drivers built in.

```bash
cd debian-gta4l
SOURCE_DATE_EPOCH=1796561964 python3 scripts/build-bootimg.py \
  --kernel out/kernel-passthrough/Image.gz \
  --initramfs out/images/initrd.img-7.2.0-debian-gta4l \
  --dtb out/kernel-passthrough/sm6115-samsung-gta4l.dtb \
  --uboot out/uboot/u-boot-nodtb.bin.gz \
  --uboot-dtb out/uboot/sm6115-samsung-gta4l.dtb \
  --cmdline 'root=PARTLABEL=userdata rw rootwait console=ttyMSM0,115200 console=tty0 quiet loglevel=3 rcupdate.rcu_expedited=1 kpti=off clk_ignore_unused pd_ignore_unused' \
  --out out/images/boot-passthrough.img \
  --odin-tar out/images/gta4l-debian-boot-passthrough.tar
```

`file` output

```text
boot-passthrough.img:              Android bootimg, kernel (0x8000), ramdisk (0x20000000), page size: 4096, cmdline (root=PARTLABEL=userdata rw rootwait console=ttyMSM0,115200 console=tty0 quiet loglevel=3 rcupdate.rcu_expedited=1 kpti=off clk_)
gta4l-debian-boot-passthrough.tar: POSIX tar archive
```

The Android v2 header, complete cmdline, section offsets and Android image ID were verified. The FIT starts at byte 524,288. The Odin USTAR archive's sole `boot.img` member matches the Android image byte for byte. Both existing Android boot images retained their original SHA-256 digests.

## FIT verification

`dumpimage -l` on the FIT extracted from the Android ramdisk section

```text
FIT description: SM-T500 Debian
Created:         Sun Dec  6 21:59:24 2026
 Image 0 (kernel-1)
  Description:  Debian Linux
  Created:      Sun Dec  6 21:59:24 2026
  Type:         Kernel Image
  Compression:  gzip compressed
  Data Size:    12859154 Bytes = 12557.77 KiB = 12.26 MiB
  Architecture: AArch64
  OS:           Linux
  Load Address: 0x80000000
  Entry Point:  0x80000000
  Hash algo:    sha256
  Hash value:   b322ef9a768ac7bd415b339580525c3b40bf8ad516f77f750c913dc10e72eee6
 Image 1 (ramdisk-1)
  Description:  Debian initramfs
  Created:      Sun Dec  6 21:59:24 2026
  Type:         RAMDisk Image
  Compression:  uncompressed
  Data Size:    11038158 Bytes = 10779.45 KiB = 10.53 MiB
  Architecture: AArch64
  OS:           Linux
  Load Address: unavailable
  Entry Point:  unavailable
  Hash algo:    sha256
  Hash value:   947fe7e4fcfee2dd64b04d9f76146f59493c20ccd2f72464dce77b46db8a6ad5
 Image 2 (fdt-1)
  Description:  sm6115-samsung-gta4l
  Created:      Sun Dec  6 21:59:24 2026
  Type:         Flat Device Tree
  Compression:  uncompressed
  Data Size:    71781 Bytes = 70.10 KiB = 0.07 MiB
  Architecture: AArch64
  Hash algo:    sha256
  Hash value:   baa2dd6c4319e92a2861566f05e5129f3b6e58531d973ba576064d2c8562264e
 Default Configuration: 'conf-1'
 Configuration 0 (conf-1)
  Description:  Boot Debian on SM-T500
  Kernel:       kernel-1
  Init Ramdisk: ramdisk-1
  FDT:          fdt-1
```

Each component was separately extracted with `dumpimage`, hashed, and compared with the FIT's recorded digest and the expected input file.

```text
kernel-1: SHA-256 PASS (12859154 bytes) b322ef9a768ac7bd415b339580525c3b40bf8ad516f77f750c913dc10e72eee6
ramdisk-1: SHA-256 PASS (11038158 bytes) 947fe7e4fcfee2dd64b04d9f76146f59493c20ccd2f72464dce77b46db8a6ad5
fdt-1: SHA-256 PASS (71781 bytes) baa2dd6c4319e92a2861566f05e5129f3b6e58531d973ba576064d2c8562264e
```

## Artifacts

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `out/kernel-passthrough/Image.gz` | 12,859,154 | `b322ef9a768ac7bd415b339580525c3b40bf8ad516f77f750c913dc10e72eee6` |
| `out/kernel-passthrough/sm6115-samsung-gta4l.dtb` | 71,781 | `baa2dd6c4319e92a2861566f05e5129f3b6e58531d973ba576064d2c8562264e` |
| `out/kernel-passthrough/modules.tar.gz` | 4,238,155 | `526510c9e28dbf11b3b56cd7e1cf7b641caa6d3fb0de8c985863533f82d3d967` |
| `out/kernel-passthrough/kernel.release` | 25 | `18b345ca6f859a97b812f9257ecf8cb1712d35afcdad6e3390b1c6a5dded1172` |
| `out/kernel-passthrough/build-info.txt` | 1,248 | `d3df6ddf6496da24110289dd850516bbdd18c31ab7b4a8fb8a7b327758e85553` |
| `out/images/boot-passthrough.img` | 24,567,808 | `c895d4537bdd95fb373c076320318107479a20ca0a5f2b04aef5981734caca5b` |
| `out/images/gta4l-debian-boot-passthrough.tar` | 24,576,000 | `ff91f823bc239ded46036f0fb91a71a1168d515802b0a6690fc9c0f3e25703f8` |

## Existing boot images and reused inputs

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `out/images/boot.img` | 24,551,424 | `cfa13d8cb8bd0bee39fc6720c690cb1afa73a02056e72b637a5b34c4186caf00` |
| `out/images/boot-perf-v2.img` | 24,567,808 | `2c77436999cb9f89e200ffa3ea64d16f7165ec5c43191f7c96729ff89c03125b` |
| `out/images/gta4l-debian-boot-perf-v2.tar` | 24,576,000 | `c75ec32b61c8a9cbe3ab27823f2f0fb6e1f6020dae3a9d54b8d6a27093c4c2b5` |
| `out/images/initrd.img-7.2.0-debian-gta4l` | 11,038,158 | `947fe7e4fcfee2dd64b04d9f76146f59493c20ccd2f72464dce77b46db8a6ad5` |
| `out/uboot/u-boot-nodtb.bin.gz` | 517,140 | `f88167c57856140a4084598a35e517e65a15dcb1470434c38cdaaa71a0e0c434` |
| `out/uboot/sm6115-samsung-gta4l.dtb` | 66,000 | `9990a33905cae7400b48aee9c04a5a44f9fbd2cddfa0a97755fb09253f9c2cde` |

## Temporary WSL2 build paths

- `/root/sm-t500-build` holds the build workspace.
- `/root/sm-t500-build/linux-gta4l` holds the shallow clone and applied patches.
- `/root/sm-t500-build/linux-out-passthrough` holds the ARM64 build, log files, packaging verification and reference replay.
- `/root/sm-t500-build/linux-out-passthrough/modules-stage` holds the staged module tree archived in `modules.tar.gz`.

# SM-T500 passthrough QA audit

**PASS — revised image, 2026-12-07 KST.** The fix held both USB input-current limit registers at 1,500 mA. The battery reported **0.000 mA** in automatic passthrough at idle and at all six samples during the 25-second four-core load. The USB current-sense signal rose under load while VPH_PWR remained near 4.335 V. Full mode produced **+773.926 mA** at eight seconds on a repeat. The first eight-second full-mode read had still shown 0 mA. The tablet was returned to `auto`, 50%–60%, with the guard timer active and enabled.

## Revised patch and verified flash

- Patch 0003 SHA-256 was `0931cd722d75bd0e1ce7f5246140cbc2a0e6ecb6fa035403b7bbf5c14621ee49`. It passed `git apply --reverse --check` against the WSL2 build checkout. The override applies only with USB attached, OTG off, and valid wall-charger APSD. It programs 1,500 mA, keeps AICL enabled, sets `USBIN_LOAD_CFG` bit 4, and forces a write of `CMD_ICL_OVERRIDE` bit 0. The 5-second worker reapplies the override if `0x1107` is below 500 mA, if charging-mode selection has cleared, or if a status read fails. Nonqualifying attachments and programming failures clear the override. `0x1109` and `0x110b` are diagnostic readbacks. The ICL setup is serialized under `wd_lock` with charger command changes. The watchdog still pets every 20 seconds, with charging restart suppressed in passthrough.
- The 24,567,808-byte Windows image, tablet staging copy and exact `/dev/mmcblk0p69` readback all matched `c895d4537bdd95fb373c076320318107479a20ca0a5f2b04aef5981734caca5b`. The embedded kernel matched `b322ef9a768ac7bd415b339580525c3b40bf8ad516f77f750c913dc10e72eee6`. The module archive digest matched the initial build, so the installed module tree was retained. The partition's 76,095,488-byte zero tail matched before and after the flash.
- The existing `/var/tmp/boot-pre-passthrough.img` matched its 100,663,296-byte recovery digest `b0a3d3784ed55d340a5f87f87c428dfe78fd0dbeed503e9bf83a6469fd0d7957` before the flash. The backup was read with `iflag=noatime` and retained. The only staging path used in this follow-up was tablet `/tmp/boot-passthrough.img`, on tmpfs. The listing under the initial audit also covers this path.
- One `systemctl reboot` was issued after the verified readback. The boot ID changed from `44a2f9b7-59b3-4674-9254-ab775d9fad05` to `b5810a02-d298-4254-962d-9c2106376963`. The revised image retained the `7.2.0-debian-gta4l-perf2` release and Oct 21 UTC build banner. The new driver logged `1500 mA override with AICL: ICL_STATUS=0x1e (1500 mA) ICL_FINAL_STATUS=0x1e POWER_PATH_STATUS=0x95` at `+1.145415 s`. The prior image had reported `0x02` in both ICL registers before this flash.

## Revised live hardware measurements

In state A the boot guard changed `1 -> 0` at 82% and monotonic `+14.122615 s`. Both ICL registers and the power path held their values in all states. `CMD_ICL_OVERRIDE` (`0x1342`) read `01`, `USBIN_LOAD_CFG` (`0x1365`) read `35`, and `USBIN_AICL_OPTIONS_CFG` (`0x1380`) read `54`. The charger was identified as APSD `0x28` throughout. These observations verify the override under the connected wall supply.

| Measurement | A — post-boot auto | B — initial full +8 s | C — auto +8 s | D — 25-second four-core load |
| --- | ---: | ---: | ---: | ---: |
| Sample time (KST) | 00:04:11 | 00:04:20 | 00:04:28 | Start 00:04:38 |
| `charging_enabled` / `0x1042` | `N` / `00` | `Y` / `01` | `N` / `00` | `N` / `00` on 26 of 26 samples |
| `0x1006` raw / masked with `0x07` | `47` / `07` | `04` / `04` | `47` / `07` | `47` / `07` on 26 of 26 samples |
| ICL `0x1107` / `0x1109` | `1e` / `1e` | `1e` / `1e` | `1e` / `1e` | `1e` / `1e` on 26 of 26 samples |
| Power path `0x110b` | `95` | `95` | `95` | `95` on 26 of 26 samples |
| Battery status / capacity | `Not charging` / 82% | `Not charging` / 82% | `Not charging` / 82% | `Not charging` / 82% throughout |
| Battery voltage (µV) | 4,257,100 | 4,257,489 | 4,270,725 | 4,259,630–4,261,771 |
| Signed battery current (mA) | 0.000 | 0.000 | 0.000 | 0.000 at all six telemetry samples |
| VPH_PWR (µV) | 4,332,222 | 4,437,519 | 4,337,283 | 4,333,779–4,335,336 |
| USB_IN (µV) | 5,297,216 | 4,978,544 | 5,293,072 | 5,109,328–5,264,000 |
| USB_IN_I sense (µV) | 186,916 | 509,623 | 225,519 | 318,425–355,211 at interior samples |
| Charger temperature (m°C) | 35,929 | 40,633 | 36,432 | 36,562–38,314 |

The initial full-mode sample showed charger state `04` and substantially increased USB current sense while the fuel-gauge report remained 0 mA. The driver's `current_now` is cached on a 10-second polling interval in ordinary operation, so an eight-second read can precede an update. On the repeat at 00:05:34 KST, the eight-second sample reported `Charging`, **+773.926 mA**, battery voltage 4,419,038 µV, USB_IN_I 538,754 µV, `0x1042=01`, `0x1006=04`, and `0x1107/0x1109=1e/1e`. At 15, 25, 35 and 45 seconds the readings were +773.926, +758.820, +744.171 and +733.032 mA. Independent raw QG current registers `0x48c2/0x48c3` changed from `00/00` in `auto` before the repeat to `dc/eb` at `full` +8 s, then returned to `00/00` at `auto` +8 s when `current_now` again reported 0 mA. The raw zero is a valid QG sample. The no-data sentinel is `0x8000`.

Four worker processes pinned to CPUs 4–7 consumed 24.926, 24.962, 24.961 and 24.953 CPU-seconds and all exited 0. Registers were sampled once per second. The same boot ID and SSH session survived and no new error-level records, watchdog charging restart, or brownout messages were observed during the load. USB_IN_I is the IIO current-sense voltage in µV. Its increase from 225,519 µV at idle to 318,425–355,211 µV under load, together with the stable rail and zero signed battery-current samples, shows the USB source supporting the measured load.

| D elapsed (s) | Battery (µV) | Battery (mA) | VPH_PWR (µV) | USB_IN (µV) | USB_IN_I sense (µV) | Charger (m°C) |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 4,261,771 | 0.000 | 4,334,946 | 5,167,472 | 331,076 | 36,562 |
| 5 | 4,260,798 | 0.000 | 4,335,141 | 5,109,328 | 355,211 | 37,649 |
| 10 | 4,260,798 | 0.000 | 4,335,336 | 5,151,888 | 342,171 | 38,087 |
| 15 | 4,259,630 | 0.000 | 4,335,141 | 5,178,880 | 318,425 | 37,924 |
| 20 | 4,259,630 | 0.000 | 4,333,779 | 5,192,384 | 319,788 | 38,249 |
| 25 | 4,259,825 | 0.000 | 4,334,946 | 5,264,000 | 214,035 | 38,314 |

## Revised post-reboot regression checks

| Check | Result | Evidence |
| --- | --- | --- |
| Boot and failed units | PASS | 0 failed units. Systemd boot time 23.717 s (7.154 s kernel + 16.563 s userspace). Graphical target after 13.916 s in userspace. |
| HS400, BBR and ZRAM | PASS | HS400 enhanced strobe, actual clock 192 MHz. TCP `bbr`, default qdisc `fq`. Active 3 GiB LZ4 ZRAM swap at priority 100. |
| Touch and Wi-Fi | PASS | `himax_hx83102e_spi` and `ath10k_snoc` loaded. Himax HX83102E Touchscreen and SM-T500 Virtual Pointer both listed. `wlan0` retained `<TABLET_IP>/24`. |
| Bluetooth, Docker and status | PASS | Bluetooth `02:xx:xx:xx:xx:xx`, `Powered: yes`. `docker ps` exited 0 and `docker.service` was active. Desktop-session `gta4l-status` exited 0 with `Display on`, NTP synchronized, and 82% at 0 mA in passthrough. |
| Kernel errors | PASS | The sorted error-level kernel journal records matched the previous boot exactly. No new error-level records appeared during load. |
| Recovery and final policy | PASS | Backup size, inode 14807, mtime, ctime and SHA-256 matched the pre-flash values. The tmpfs stage was absent after reboot. Final policy `auto`, 50% to 60%, emergency ≤15%. Guard timer active and enabled. |

## Initial image audit — 2026-12-06 KST

**FAIL — the tablet did not achieve 0 mA USB passthrough.** The boot flash and reboot passed. The automatic guard switched the charger off at 83%, and it stayed off throughout the sampled 25-second load. The battery supplied **−537.109 mA** in passthrough at idle and **−875.855 to −910.492 mA** at the four interior load samples. The rail remained powered, but the signed fuel-gauge readings show that the battery was carrying load. The tablet was left in `auto` at 50%–60% with the guard timer active and enabled.

Tested on 2026-12-06 KST via SSH to `debian@<TABLET_IP>` after one clean `systemctl reboot`.

## Code and artifact audit

| Check | Result | Evidence |
| --- | --- | --- |
| Patch integrity | PASS | Reviewed the full patch and applied driver against the P1 and P2 reports. The WSL2 source passed `git apply --reverse --check`. The patch SHA-256 was `3dfc1cea965f415b978bad0ed5df10dd6ee66ec02455995467033e592b81bc70`, matching P1. |
| Locking and teardown | PASS | The parameter callbacks, PMIC attach, charger command writes, and watchdog charging-restart path use `wd_lock`. `pmi632_apply_charging_state()` asserts the lock and does not reacquire it. Teardown synchronously cancels both work items before acquiring the lock and clearing the PMIC references. The input-limit setup and watchdog pet use separate registers outside the charger command critical section. No lock cycle was found. |
| Parsing and live readback | PASS | `kstrtobool()` runs before policy mutation and returns its parse error. The getter reads bit 0 of `0x1042` under the mutex and falls back to the requested state before attach or on read failure. The setter propagates register update errors. Both live `Y` and `N` readings matched the independent register dump. |
| Cable replug and watchdog recovery | PASS in source review | With charging disabled, attach clears the command and the 5-second poll clears it again if the hardware sets it. That branch bypasses the existing charging restart, while the watchdog is still petted every 20 seconds. The load test covered the watchdog cadence. The cable stayed connected throughout the live test. |
| `fstab` build assertion | PASS | The builder now uses one `root_fstab_entry` for generation and validation, preserving `defaults,noatime,lazytime,commit=60,errors=remount-ro`. `bash -n` passed in WSL2 Ubuntu. |
| Boot image | PASS | Windows SHA-256 `a7271ee420719e7f23c8c70afd6cb184ea017c134d71326612922a47155b47a3` matched P1. The 24,567,808-byte image fits within 100,663,296 bytes with 76,095,488 bytes to spare. The compressed kernel, DTB and initramfs were independently located byte for byte in the image. |
| Module ABI and on-device tree | PASS | `CONFIG_MODVERSIONS` is unset, the charger driver is built in, and both requested modules have `7.2.0-debian-gta4l-perf2 SMP preempt mod_unload aarch64` vermagic. SHA-256 matched the staged archive for all nine module files in their combined dependency chains, including `himax-hx83102e-spi.ko` and `ath10k_snoc.ko`. The installed module tree was retained. Both drivers loaded and worked after reboot. |

## Backup, flash and reboot

1. Backed up all 100,663,296 bytes of `/dev/mmcblk0p69` to `/var/tmp/boot-pre-passthrough.img`. The backup and an independent partition read both hashed to `b0a3d3784ed55d340a5f87f87c428dfe78fd0dbeed503e9bf83a6469fd0d7957`. The backup still matched that hash after reboot.
2. The prior boot image prefix hashed to `112df65f5afc99aa46ff698ae47bf74e7159df0c596b41a8ad0faa8e60ddc92e`. The local `boot-perf-v2.img` had a different digest, so the live backup is the record of the exact prior image. Its Android v2 header described a 24,567,808-byte image, the same size as the replacement. The remaining 76,095,488 bytes matched `/dev/zero`.
3. Copied the 24,567,808-byte image to `/tmp/boot-passthrough.img`, verified the Windows-to-tablet SHA-256, then wrote it to `/dev/mmcblk0p69` with `bs=4096 conv=fsync` and ran `sync`. The required 24,567,808-byte readback matched `a7271ee420719e7f23c8c70afd6cb184ea017c134d71326612922a47155b47a3`. The entire tail still matched `/dev/zero`, so padding was unnecessary. This was the only raw partition write.
4. Issued one clean reboot after readback verification. SSH returned with boot ID `44a2f9b7-59b3-4674-9254-ab775d9fad05`, previously `a21e650d-aa3c-4ce8-919b-cb70a2cbef7e`. The new `uname -a` showed `7.2.0-debian-gta4l-perf2 #1 SMP PREEMPT Wed Oct 21 16:38:55 UTC 2026 aarch64`. The October UTC timestamp matches the packaged kernel banner and the WSL2 build's `UTS_VERSION`. The checklist's expected Dec 6 build timestamp did not match the artifact. The verified image, new sysfs attribute and live register control confirmed that the passthrough build booted.

## Live hardware telemetry

**State A — automatic guard.** The boot journal logged `passthrough enabled (1 -> 0): capacity 83% >= stop 60%` at monotonic `+13.740 s`, before any manual command. The first SSH check found `auto`, 50%–60% with an emergency floor of 15%, `charging_enabled=N`, `0x1042=00`, and `0x1006=47`. The battery reported `Not charging`, 83%, 4,154,332 µV and **−538.483 mA**. The ADC reported VPH_PWR 4,143,036 µV, USB_IN 5,444,624 µV, USB_IN_I 159,991 µV and charger temperature 34,940 m°C. `gta4l-status` showed `[auto 50-60%, kernel=passthrough]`.

| Measurement | B — Charging commanded ON, `full` + 6 s | C — Passthrough idle, `auto` + 8 s | D — Passthrough, four-core load |
| --- | ---: | ---: | ---: |
| System time (KST) | 23:50:12 | 23:50:21 | 25-second interval after C |
| Sysfs `charging_enabled` | `Y` | `N` | `N` at all 26 samples |
| PMI632 `0x1042` | `01` | `00` | `00` at all 26 samples |
| PMI632 `0x1006` raw | `03` | `47` | `47` at all 26 samples |
| `0x1006 & 0x07` | `03` | `07` (disabled) | `07` (disabled) |
| `qcom-qg-battery/status` | `Not charging` | `Not charging` | `Not charging` |
| Battery capacity | 83% | 83% | 83% → 82% |
| Battery voltage (µV) | 4,148,103 | 4,145,573 | 4,055,261–4,144,989 |
| Signed battery current (mA) | −540.619 | −537.109 | −910.492 to −429.840, including endpoints |
| ADC `in_voltage_vph_pwr_input` (µV) | 4,137,975 | 4,136,418 | 4,036,764–4,089,705 |
| ADC `in_voltage_usb_in_v_div_16_input` (µV) | 5,444,624 | 5,445,664 | 5,440,480–5,444,624 |
| ADC `in_voltage_usb_in_i_uv_input` (µV) | 160,121 | 160,121 | 159,796–160,056 |
| ADC `in_temp_chg_temp_input` (m°C) | 34,972 | 34,989 | 35,183–36,319 |
| `gta4l-charge status` | `full`, `charging`, `Not charging`, 83%, −541 mA | `auto`, `passthrough`, `Not charging`, 83%, −537 mA | `auto`, `passthrough`, `Not charging`, 82%, −803 mA at completion |

The prior kernel was actively charging shortly before the flash, with `0x1042=01`, `0x1006=04`, `Charging`, +591 mA, USB_IN 4.851 V and USB_IN_I 398,615 µV. In state B the new kernel enabled the command bit, but the battery still discharged. Switching to state C reduced the discharge reading by only 3.510 mA. The raw status byte was `0x47`, above the literal `0x07` in the checklist. Its low three bits matched the driver's disabled status. In the post-load `auto` snapshot, USB input presence was asserted (`0x1306=01`, `0x1310=10`), the port reported sink, and `ICL_STATUS` was `0x02`, equivalent to 100 mA with the driver's 50 mA step. The configured limit remained 1500 mA (`0x1370=1e`). These readings leave the cause of the input-current limitation unresolved.

### State D samples

Four CPU workers were pinned to cores 4–7 for 25 seconds. All exited 0 and consumed 24.961, 24.921, 24.962 and 24.963 CPU-seconds respectively. The charger registers were checked each second. The six full telemetry samples are below. The last row is the 25-second endpoint as the workers finished.

| Elapsed (s) | `0x1042` / `0x1006` | Battery (%) | Battery (µV) | Battery (mA) | VPH_PWR (µV) | USB_IN (µV) | USB_IN_I (µV) | Charger (m°C) |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | `00` / `47` | 83 | 4,144,989 | −429.840 | 4,089,705 | 5,444,624 | 159,991 | 35,183 |
| 5 | `00` / `47` | 83 | 4,081,927 | −875.855 | 4,044,354 | 5,444,624 | 159,991 | 35,410 |
| 10 | `00` / `47` | 83 | 4,081,927 | −875.855 | 4,036,764 | 5,443,584 | 159,796 | 35,783 |
| 15 | `00` / `47` | 83 | 4,055,261 | −910.492 | 4,055,058 | 5,444,624 | 160,056 | 35,946 |
| 20 | `00` / `47` | 83 | 4,055,261 | −910.492 | 4,049,025 | 5,440,480 | 159,861 | 36,205 |
| 25 | `00` / `47` | 82 | 4,072,973 | −803.223 | 4,084,254 | 5,441,520 | 159,991 | 36,319 |

The same boot ID and SSH session survived the load. There were zero additional kernel error-level records during the test. The kernel logged `PMI632 charger watchdog is being petted every 20 s` and `charging disabled (passthrough on)` at `+13.701 s` and `+67.475 s`. There were no watchdog charging-restart or brownout messages. A final idle check at 23:51:28 found 82%, about −542 mA, and the timer still active.

## Boot, passthrough and regression matrix

| Check | Result | Evidence |
| --- | --- | --- |
| Verified flash and new kernel boot | PASS | Matching partition readback, changed boot ID, and root-owned `0644` `charging_enabled` attribute. |
| Expected Dec 6 `uname` build timestamp | FAIL | Actual banner is Oct 21 UTC and matches the packaged artifact. |
| Failed systemd units and startup | PASS | `0 loaded units listed`. Kernel 6.815 s + userspace 16.420 s = 23.235 s. Graphical target after 13.642 s in userspace. |
| Automatic charging cut-off above 60% | PASS | Guard changed `Y` to `N` at 83% on boot. Final mode `auto`, 50%–60%, emergency ≤15%, timer active and enabled. |
| Actual charging in `full` | FAIL | `Y` / `01` confirmed, but the battery was `Not charging` at −540.619 mA. |
| Charger disable and watchdog stability | PASS | `N` / `00` for every sampled load point. Raw `0x1006=47` had low bits `07` as specified by the driver. No brownout or charging restart observed. |
| Literal raw disabled status `0x1006=07` | FAIL | Raw register value was `47` in states A, C and D. |
| Near-zero battery current and USB-only system load | FAIL | Battery discharged in both modes and carried up to 910.492 mA under load. |
| eMMC timing | PASS | `mmc HS400 enhanced strobe`, 8-bit bus, actual clock 192 MHz. |
| TCP and qdisc | PASS | TCP `bbr`, default qdisc `fq`. `fq` was installed on `usb0` and the Tailscale transmit queues. `wlan0` retained `noqueue`. |
| ZRAM, `gta4l-perf`, earlyoom | PASS | `/dev/zram0` 3 GiB LZ4 swap, priority 100. `gta4l-perf status` showed boot and current profile `performance`. `earlyoom` active. |
| `gta4l-status` | PASS | Exit 0 with the expected charger state and desktop-session `Display on`. An SSH root call also exited 0 and displayed `Display unavailable`. |
| VT7 and locale | PASS | `loginctl` session 1 was `debian`, `seat0`, class `user`, `tty7`. Running `labwc` had `LANG=ko_KR.UTF-8`. |
| Desktop daemons | PASS | `labwc` (793), `waybar` (853), `wvkbd-gta4l` (858), `fcitx5` (857), `gta4l-touch-gestures` (851 via Python), `swayidle` (852). |
| Touch and Wi-Fi modules | PASS | Both modules loaded. `libinput` showed Himax HX83102E Touchscreen (`event3`) and SM-T500 Virtual Pointer (`event5`). `wlan0` was bound to `ath10k_snoc` and up at `<TABLET_IP>/24`. |
| Bluetooth and NTP | PASS | `02:xx:xx:xx:xx:xx`, `Powered: yes`. `System clock synchronized: yes`. |
| Docker | PASS | `docker ps` under `debian` exited 0 with zero running containers. The call woke the socket-activated `dockerd` (PID 2022) and `docker.service` reported active. |
| Kernel errors compared with the prior boot | PASS | The sorted error-level kernel journal records matched exactly across boots. Eight existing records covered the pin bias, Adreno firmware, codec and VA macro properties, three SoundWire mismatches and MultiMedia1 routing. No new records appeared during load. |

## Temporary build and staging paths

| Host and exact path | Contents or cleanup condition |
| --- | --- |
| WSL2 `ubuntu:/root/sm-t500-build` | Shared Track P1 build workspace. Other build outputs also live here, so retain the parent while any are needed. |
| WSL2 `ubuntu:/root/sm-t500-build/linux-gta4l` | Track P1 shallow kernel clone with applied patches. Already listed in the cleanup manifest. |
| WSL2 `ubuntu:/root/sm-t500-build/linux-out-passthrough` | Track P1 ARM64 build, logs, packaging verification and reference replay. |
| WSL2 `ubuntu:/root/sm-t500-build/linux-out-passthrough/modules-stage` | Track P1 staging tree archived as `modules.tar.gz`. |
| SM-T500 `debian@<TABLET_IP>:/var/tmp/boot-pre-passthrough.img` | Track P3 exact pre-flash 96 MiB boot backup. Keep while the previous boot image is needed for recovery. |
| SM-T500 `debian@<TABLET_IP>:/tmp/boot-passthrough.img` | Track P3 flash staging file. Was present before reboot and absent afterward because `/tmp` is tmpfs. |
| SM-T500 `debian@<TABLET_IP>:/var/backups/gta4l-charge-predeploy` | Track P2 userspace recovery directory containing `gta4l-status` and `80-gta4l.preset`. |
| SM-T500 `debian@<TABLET_IP>:/tmp/gta4l-charge` | Track P2 temporary CLI copy on pre-reboot `/tmp` tmpfs. |
| SM-T500 `debian@<TABLET_IP>:/tmp/gta4l-charge-deploy` | Track P2 deployment staging on pre-reboot `/tmp` tmpfs. |
| SM-T500 `debian@<TABLET_IP>:/tmp/gta4l-charge-test.9orZ8O` | Track P2 mock-sysfs fixture on pre-reboot `/tmp` tmpfs. |
| SM-T500 `debian@<TABLET_IP>:/tmp/test-gta4l-charge.sh` | Track P2 test script copy on pre-reboot `/tmp` tmpfs. |
| SM-T500 `debian@<TABLET_IP>:/run/gta4l-charge.knob-missing` | Track P2's pre-reboot `/run` stamp for a missing kernel parameter. |
| Windows `<HOST_SCRATCH>\stage` | Track P2 Windows deployment staging. |
| Windows `<HOST_SCRATCH>\test-gta4l-charge.sh` | Track P2 mock-sysfs test source. |

Track P3 created no additional temporary files in Windows or WSL2. The 100 mA limit and its live retest are documented in the revised image audit above.

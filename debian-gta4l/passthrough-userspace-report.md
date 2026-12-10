# Track P2: Userspace 50–60% Passthrough Guard (SM-T500)

Date: 2026-12-06. Live target: `debian@<TABLET_IP>`, kernel `7.2.0-debian-gta4l-perf2`. The passthrough kernel had not been flashed yet, so `/sys/module/pmi632_chg_wdog/parameters/charging_enabled` did not exist during these checks.

## What was added

| Repo file | Live path | Mode | Change |
|---|---|---|---|
| `overlay/etc/default/gta4l-charge` | `/etc/default/gta4l-charge` | 0644 | new: `auto`, 50, 60, 15 |
| `overlay/usr/local/bin/gta4l-charge` | `/usr/local/bin/gta4l-charge` | 0755 | new POSIX `sh` CLI |
| `overlay/etc/systemd/system/gta4l-charge-guard.service` | same | 0644 | new oneshot running `gta4l-charge apply` |
| `overlay/etc/systemd/system/gta4l-charge-guard.timer` | same | 0644 | new: OnBootSec=10s, OnUnitActiveSec=30s, AccuracySec=5s |
| `overlay/etc/systemd/system-preset/80-gta4l.preset` | same | 0644 | added `enable` lines for the service and timer |
| `overlay/usr/local/bin/gta4l-status` | same | 0755 | Battery line gets a `[mode START-STOP%, kernel=…]` suffix |
| `scripts/build-rootfs-and-images.sh` | — | — | `chmod 0755` on gta4l-charge/gta4l-status after the overlay copy, checks that both are mode 755, and checks that the service and timer are `enabled` |

SHA-256 of the live files matches the repo files:

```
1c8df5e3…d0ab69  /usr/local/bin/gta4l-charge
393e4cad…a25af7  /usr/local/bin/gta4l-status
d614cfb6…eee141  /etc/default/gta4l-charge
95659347…0a15a8  /etc/systemd/system/gta4l-charge-guard.service
3c0556c1…a440f1  /etc/systemd/system/gta4l-charge-guard.timer
c46aff31…85f555  /etc/systemd/system-preset/80-gta4l.preset
```

Before overwriting, the live `gta4l-status` and preset were confirmed to be byte-identical to the repo's previous versions. Copies of them were also saved in `/var/backups/gta4l-charge-predeploy/` on the tablet.

## How `gta4l-charge` works

- **Config:** the file is parsed with `sed`, not sourced. If the mode is invalid it falls back to `auto`. Bad numbers fall back to 50/60/15.
- **Kernel knob:** reads of `1|Y|y|true` count as charging and `0|N|n|false` as passthrough. It writes `1`/`0`, reads the value back to confirm, and exits non-zero if the readback doesn't match.
- **`apply`:**
  - If the knob is missing, it logs "kernel passthrough sysfs not available yet" once per boot (using a stamp file at `/run/gta4l-charge.knob-missing`) and exits 0.
  - If the capacity is not an integer from 0 to 100, it changes nothing and exits 0.
  - The emergency floor (`cap <= 15` → `1`) is checked before the mode.
  - Then the mode decides: `full` → 1, `passthrough` → 0, and `auto` → `cap >= STOP` → 0, `cap <= START` → 1, anything in between leaves the state alone.
  - It writes and logs (`logger -t gta4l-charge` plus stdout) only when the state actually changes, so the 30 s timer does not flood the journal.
- **`auto|passthrough|full` and `set START STOP`:** these need root and give a clear error otherwise. `set` checks `20 <= START < STOP <= 95` and switches to `auto`. Both rewrite `/etc/default/gta4l-charge` in place with `printf >` (no temp files, nothing deleted), then run `apply` and print `status`.
- **Test-only overrides:** the paths can be changed with `GTA4L_CHARGE_CONFIG`, `_KNOB`, `_BATTERY`, `_ADC` and `_MISSING_STAMP`. The systemd unit and `sudo` both start with a clean environment, so these do not affect normal use.

## Unit tests (mock sysfs, run on the tablet with dash)

Test script: `<HOST_SCRATCH>\test-gta4l-charge.sh` (copied to `/tmp/test-gta4l-charge.sh` on the tablet).

```
PASS  cap=78 enters passthrough             mode=auto        cap=78  knob 1 -> 0
PASS  cap=55 while 0 stays 0                mode=auto        cap=55  knob 0 -> 0
PASS  cap=50 resumes charging               mode=auto        cap=50  knob 0 -> 1
PASS  cap=55 while 1 stays 1                mode=auto        cap=55  knob 1 -> 1
PASS  cap=60 enters passthrough             mode=auto        cap=60  knob 1 -> 0
PASS  sysfs Y/N format: cap=78 Y -> 0       mode=auto        cap=78  knob Y -> 0
PASS  sysfs Y/N format: cap=40 N -> 1       mode=auto        cap=40  knob N -> 1
PASS  passthrough + cap=14 emergency        mode=passthrough cap=14  knob 0 -> 1
PASS  passthrough + cap=15 emergency edge   mode=passthrough cap=15  knob 0 -> 1
PASS  passthrough + cap=30 holds 0          mode=passthrough cap=30  knob 1 -> 0
PASS  full + cap=80 charges                 mode=full        cap=80  knob 0 -> 1
PASS  unreadable capacity leaves state      mode=auto        cap=garbage knob 0 -> 0
PASS  capacity 101 leaves state             mode=auto        cap=101 knob 1 -> 1
PASS  invalid mode falls back to auto       mode=bogus       cap=70  knob 1 -> 0
PASS  no output when state unchanged
PASS  missing knob: exit 0, logged once
PASS  status: Kernel knob    unsupported (awaiting kernel)
RESULT: 17 passed, 0 failed
```

The test script did not stub out `logger`, so the mock state changes also appear in the tablet's journal at 23:29:07, with test paths under `/tmp/gta4l-charge-test.*`. They don't affect anything, but they are not real charger events.

## Live checks (before the passthrough kernel)

- `sh -n` passes on both scripts. `systemd-analyze --man=no verify` on both units prints nothing and returns rc=0.
- `systemctl enable gta4l-charge-guard.service` and `enable --now gta4l-charge-guard.timer` both report `enabled`. The timer fires every 30 s, and the service exits with `status=0/SUCCESS`.

```
$ gta4l-charge status
Mode           auto
Thresholds     50%..60% (emergency <= 15%)
Kernel knob    unsupported (awaiting kernel)
Battery        80%
Status         Charging
Voltage        4.419 V
Current        +868 mA
VPH_PWR        4.438 V
USB_IN         4.857 V
Charger temp   39.1 C

$ gta4l-charge apply; echo rc=$?          -> rc=0 (both as a normal user and with sudo)
$ gta4l-charge auto                       -> "run it with sudo", rc=1
$ sudo gta4l-charge set 60 50             -> "require 20 <= START < STOP <= 95", rc=1
$ sudo gta4l-charge auto                  -> rc=0; config rewritten byte-identical (sha d614cfb6…)

$ gta4l-status | grep Battery
Battery       80% (Charging, +868 mA / 4.42 V / +3.8 W) [auto 50-60%, kernel=awaiting passthrough kernel]

journal: gta4l-charge[4982]: kernel passthrough sysfs not available yet (/sys/module/pmi632_chg_wdog/parameters/charging_enabled); nothing to do
$ systemctl --failed   -> 0 loaded units listed.
```

When the kernel knob is present, the suffix reads `[auto 50-60%, kernel=charging]` or `[auto 50-60%, kernel=passthrough]`.

## After Track P3 flashes the kernel and reboots

No change is needed: the timer runs `apply` 10 s after boot. With the battery around 80% in `auto` mode, it should write `0` and log `passthrough enabled (1 -> 0): capacity 80% >= stop 60%`. To check, run `gta4l-charge status`: `Kernel knob` should show `passthrough` and `Current` should be close to 0 mA.

## Notes / out of scope

- `scripts/build-rootfs-and-images.sh` has an existing uncommitted change (not from P2): it writes fstab with `noatime,lazytime,commit=60,…`, but the later check still `grep`s for the old `defaults,noatime,errors=remount-ro` line. A fresh build will therefore fail at that check. I left it alone because it belongs to the perf2 work.
- Leftover temporary files: `/tmp/gta4l-charge`, `/tmp/test-gta4l-charge.sh`, `/tmp/gta4l-charge-test.*`, `/tmp/gta4l-charge-deploy/` on the tablet (tmpfs, gone after reboot), and the local folder `<HOST_SCRATCH>\stage\`. Nothing was deleted.

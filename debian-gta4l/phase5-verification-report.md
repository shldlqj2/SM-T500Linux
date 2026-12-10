# SM-T500 Phase 5 live verification

Verified on 2026-12-06 KST over SSH at `debian@<TABLET_IP>`. The unit is a `gta4lwifi` with the `hx83102e_lide_hsd_video` panel and hardware SoC ID `444`. It remained reachable throughout the installer, two graphical logins, and the container test. No reboot or partition flash was performed.

## Console, disk, and idle memory

APT initially rejected the Debian repository signatures because the tablet clock was set to April 2026. Setting it from the workstation clock on December 6 let APT verify all three repositories under its normal signature policy.

During the initial, unguarded APT install, Debian's `initramfs-tools` trigger regenerated the regular file `/boot/initrd.img-7.2.0-debian-gta4l` on the root filesystem at 17:10:04 KST. This was a deviation from the requested `/boot` constraint. `/boot` is a directory on the root filesystem, and no command wrote to the separate raw `boot` or `dtbo` partitions. The final installer protects `/boot` with a read-only bind mount and skips the initramfs update in a private mount namespace during package installation. The guarded installer completed a second live run with all packages already present, and the file's size and timestamp stayed at 11,128,739 bytes and 17:10:04 KST.

`sysctl --system` applied `kernel.printk = 3 4 1 3` from `/etc/sysctl.d/91-gta4l-printk.conf`. The updated resize helper is at `/usr/local/sbin/gta4l-resize-rootfs` with mode `0755`. The check below was taken with Labwc, its desktop bar, Docker, and both FastRPC services running.

```text
$ uname -a
Linux sm-t500 7.2.0-debian-gta4l #1 SMP PREEMPT Sun Dec  6 14:54:38 KST 2026 aarch64 GNU/Linux

$ free -h
               total        used        free      shared  buff/cache   available
Mem:           2.6Gi       491Mi       418Mi        45Mi       1.9Gi       2.1Gi
Swap:          2.0Gi          0B       2.0Gi

$ df -h /
Filesystem       Size  Used Avail Use% Mounted on
/dev/mmcblk0p80   22G  2.5G   20G  12% /

$ systemctl --failed
  UNIT LOAD ACTIVE SUB DESCRIPTION

0 loaded units listed.
```

## Labwc, greetd, and screen

Debian ships `_greetd` (UID 100). `greetd.service` is enabled and active under the default `graphical.target`, with zero service restarts. `getty@tty1.service` is masked and inactive. Both logins were tested by entering the local account credentials on the live tuigreet screen via a virtual keyboard on the tablet. The initial login succeeded without journal warnings. During the second login the journal recorded one `pam_authenticate: AUTH_ERR` and one `client loop failed: i/o error: Broken pipe (os error 32)`, then logged a successful session on the same greetd PID. The journal had no warnings after that successful login.

```toml
[terminal]
vt = 1

[default_session]
command = "/usr/bin/tuigreet --time --remember --cmd labwc"
user = "_greetd"
```

The overlays were installed with LF endings in `/etc/skel/.config` and `/home/debian/.config`. The active session ran as `debian` on `seat0` and `tty1`, with Labwc, Waybar, swaybg, and wvkbd running. Wayland EGL reported Freedreno `FD610`, OpenGL 4.6, and OpenGL ES 3.2. Labwc initially reported `Transform: normal` despite the kernel DTS rotation. Its autostart now sets `270` and scale `1.5` explicitly for `DSI-1`. The result below came from a fresh login using the installed autostart. A `grim` capture measured exactly 2000 × 1200 pixels.

```text
$ wlr-randr
DSI-1 "(null) (null) (DSI-1)"
  Make: (null)
  Model: (null)
  Serial: (null)
  Physical size: 135x226 mm
  Enabled: yes
  Modes:
    1200x2000 px, 60.000000 Hz (preferred, current)
  Position: 0,0
  Transform: 270
  Scale: 1.500000
  Adaptive Sync: disabled
```

Both brightness keybindings and Labwc menu controls use `brightnessctl --min-value=45`. The deployed backlight rule allowed the `debian` user to adjust brightness. A 100% decrement stopped at **45/4095** (about 1.1%), and the test restored **512/4095**.

## PipeWire and WirePlumber

`pipewire.service`, `wireplumber.service`, and `pipewire-pulse.service` were active for UID 1000. WirePlumber's default nodes resolve to the Samsung ALSA card and the existing S16LE policy. A concurrent silent playback and timed capture opened the physical ALSA streams at **S16_LE, 48 kHz, two channels**. Playback exited 0 and capture ran to the test timeout. `aplay -l` and `arecord -l` both reported MultiMedia1 and MultiMedia2 on `Samsung-Galaxy-Tab-A7`.

```text
$ XDG_RUNTIME_DIR=/run/user/1000 wpctl status
PipeWire 'pipewire-0' [1.4.2, debian@sm-t500, cookie:3870251912]
Audio
 ├─ Devices:
 │      48. Built-in Audio                      [alsa]
 ├─ Sinks:
 │  *   49. Built-in Audio Speakers             [vol: 0.40]
 ├─ Sources:
 │  *   50. Built-in Audio Built-in microphone  [vol: 1.00]
Video
 ├─ Devices:
 │      34. Qualcomm Venus video decoder        [v4l2]

$ wpctl inspect @DEFAULT_AUDIO_SINK@    # relevant properties
    alsa.card_name = "Samsung-Galaxy-Tab-A7"
    audio.format = "S16LE"
  * node.name = "alsa_output.platform-sound.HiFi__Speaker__sink"

$ wpctl inspect @DEFAULT_AUDIO_SOURCE@  # relevant properties
    alsa.card_name = "Samsung-Galaxy-Tab-A7"
    audio.format = "S16LE"
  * node.name = "alsa_input.platform-sound.HiFi__Mic1__source"

/proc/asound/card0/pcm0p/sub0/hw_params
access: MMAP_INTERLEAVED
format: S16_LE
channels: 2
rate: 48000 (48000/1)

/proc/asound/card0/pcm1c/sub0/hw_params
access: MMAP_INTERLEAVED
format: S16_LE
channels: 2
rate: 48000 (48000/1)
```

## Native Docker

`docker.service` is enabled and active. The test ran as `debian` using its newly added `docker` group membership. `/etc/docker/daemon.json` uses the `json-file` log driver with `max-size=10m` and `max-file=3`. Docker's inspection of the real container confirmed both limits were in effect. The completed smoke-test container `gta4l-phase5-hello` was retained under the no-deletion policy.

```text
$ docker info
Client:
 Version:    26.1.5+dfsg1
 Context:    default
 Debug Mode: false
 Plugins:
  compose: Docker Compose (Docker Inc.)
    Version:  2.26.1-4
    Path:     /usr/libexec/docker/cli-plugins/docker-compose

Server:
 Containers: 1
  Running: 0
  Paused: 0
  Stopped: 1
 Images: 1
 Server Version: 26.1.5+dfsg1
 Storage Driver: overlay2
  Backing Filesystem: extfs
  Supports d_type: true
  Using metacopy: false
  Native Overlay Diff: true
  userxattr: false
 Logging Driver: json-file
 Cgroup Driver: systemd
 Cgroup Version: 2
 Plugins:
  Volume: local
  Network: bridge host ipvlan macvlan null overlay
  Log: awslogs fluentd gcplogs gelf journald json-file local splunk syslog
 Swarm: inactive
 Runtimes: io.containerd.runc.v2 runc
 Default Runtime: runc
 Init Binary: docker-init
 containerd version: 1.7.24~ds1-6+deb13u1
 runc version: 1.1.15+ds1-2+deb13u1
 init version:
 Security Options:
  apparmor
  seccomp
   Profile: builtin
  cgroupns
 Kernel Version: 7.2.0-debian-gta4l
 Operating System: Debian GNU/Linux 13 (trixie)
 OSType: linux
 Architecture: aarch64
 CPUs: 8
 Total Memory: 2.624GiB
 Name: sm-t500
 ID: <REDACTED_DOCKER_ID>
 Docker Root Dir: /var/lib/docker
 Debug Mode: false
 Experimental: false
 Insecure Registries:
  127.0.0.0/8
 Live Restore Enabled: false

$ docker run --name gta4l-phase5-hello hello-world
Unable to find image 'hello-world:latest' locally
latest: Pulling from library/hello-world
58dee6a49ef1: Pulling fs layer
58dee6a49ef1: Verifying Checksum
58dee6a49ef1: Download complete
58dee6a49ef1: Pull complete
Digest: sha256:1e4c05b897a751332ce85c7e9449da2d93514ea2dea6dbb0e2753c9e949b2bfa
Status: Downloaded newer image for hello-world:latest

Hello from Docker!
This message shows that your installation appears to be working correctly.
...
    (arm64v8)

$ docker inspect --format='{{.State.Status}} {{.State.ExitCode}} {{json .HostConfig.LogConfig}}' gta4l-phase5-hello
exited 0 {"Type":"json-file","Config":{"max-file":"3","max-size":"10m"}}

$ docker image inspect --format='{{.Architecture}}' hello-world
arm64
```

## FastRPC and SoC 444 sensor data

The deployed patched daemon at `/usr/local/bin/hexagonrpcd-gta4l` is mode `0755` and matches SHA-256 `bfa7186fb18da7e56b080cf50836b2d424dbd8a10e43912f811b5d754b2e98a2`. The SoC 444 data was installed under `/usr/share/qcom/sm6115/Samsung/gta4l/`, including 260 sensor files. FastRPC sysusers and udev rules were applied. `/dev/fastrpc-adsp` was `0660 root:fastrpc`, and the two daemons ran under the `fastrpc` account.

```text
hexagonrpcd-adsp-rootpd.service     enabled  active (running)  PID 8913  NRestarts=0
hexagonrpcd-adsp-sensorspd.service  enabled  active (running)  PID 8915  NRestarts=0
gta4l-sensors-sleep.service        enabled  inactive (dead)   NRestarts=0

remoteproc0 modem running
remoteproc1 adsp running
remoteproc2 cdsp running

17:11:31 rootpd: Could not open .//lowi//lowi_lp.conf: No such file or directory
17:11:32 sensorspd: Could not open testsig-0x7a1e8a98.so: No such file or directory
17:11:32 sensorspd: Could not open testsig.so: No such file or directory
```

The five-second `dmesg` and journal check showed no new matching ADSP, FastRPC, remoteproc, or crash events after service startup. The historical boot messages in `dmesg` showed normal modem startup. The final kernel journal check also had no matching events since 17:11:30 KST. `aplay -l` still listed both Samsung playback devices immediately after the service start. The later PipeWire playback and capture tests opened both physical audio streams.

`gta4l-sensors-sleep.service` is wired to `sleep.target` and is idle while the tablet is awake. Its start action quiesces the sensor services, so the live stability test left it armed for the next suspend instead of manually quiescing the running stack. Suspend/resume and application-level sensor readings remain unverified.

SSC userspace is deferred to Phase 5B. The live Trixie package indexes returned no candidates for `libssc`, `libssc2` or `libssc-dev`. The available `iio-sensor-proxy` is `3.7-3`, which lacks SSC integration. Phase 5B needs a clean Trixie arm64 build of libssc and iio-sensor-proxy 3.8 or newer with `-Dssc-support=enabled`, followed by linkage and `AF_QIPCRTR` service checks and a live `monitor-sensor` run. [Trixie package and build notes](packages-trixie.md#phase-5-sensor-packages)

## Qualcomm Venus

The V4L2 decoder exposes H.264 and HEVC compressed input and NV12 and QCOM compressed 8-bit capture. This was a capability enumeration test.

```text
$ v4l2-ctl --device=/dev/video0 --list-formats-out
ioctl: VIDIOC_ENUM_FMT
        Type: Video Output Multiplanar

        [0]: 'H264' (H.264, compressed, dyn-resolution)
        [1]: 'HEVC' (HEVC, compressed, dyn-resolution)

$ v4l2-ctl --device=/dev/video0 --list-formats
ioctl: VIDIOC_ENUM_FMT
        Type: Video Capture Multiplanar

        [0]: 'NV12' (Y/UV 4:2:0)
        [1]: 'Q08C' (QCOM Compressed 8-bit Format, compressed)
```

## Reproduction

Copy the `debian-gta4l` tree to the tablet with its overlays, SoC 444 firmware data, and `out/userspace/hexagonrpcd-gta4l` built by `scripts/build-hexagonrpcd.sh`. From that tree run `sudo bash scripts/install-phase5-on-device.sh`. The installer checks the target SoC, userdata root device, registry metadata, and daemon checksum. It waits for the ADSP and audio checks before enabling the FastRPC units at boot. [Phase 5 installer](scripts/install-phase5-on-device.sh)

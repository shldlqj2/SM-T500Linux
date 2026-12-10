# Track B — Venus hardware video decode, Mesa Freedreno/Turnip and Firefox on SM-T500

Measured on 2026-12-06 on the live tablet (`debian@<TABLET_IP>`).

| Item | Version / value |
|---|---|
| Kernel | `7.2.0-debian-gta4l` (aarch64, 8 CPUs) |
| Venus | `qcom-venus 5a00000.video-codec`, firmware 6.0.49 (decoder only; the encoder needs ≥ 6.0.55, so the kernel leaves it off) |
| `/dev/video0` OUTPUT formats | `H264`, `HEVC` (only these two) |
| ffmpeg / mpv / GStreamer | 7.1.6 / 0.40.0 / 1.26.2 |
| Mesa | 25.0.7-2+deb13u1 |
| Firefox | 153.8.0esr |
| Display | DSI-1 1200x2000 @ 60 Hz, **transform 90, scale 1.5**, labwc with `WLR_RENDERER=gles2` |

Packages installed (`apt-get -o DPkg::Lock::Timeout=120 install --no-install-recommends`): `ffmpeg`, `yt-dlp`, `gstreamer1.0-tools`. `mpv` and `wl-clipboard` were already installed. Nothing was removed.

## 1. Decode benchmark: software vs Venus (ffmpeg, `-f null`, `-benchmark`)

Test clips are 10 s, 1920x1080 at 60 fps (600 frames), made with `testsrc2`: H.264 High at 8 Mb/s (`/tmp/test-1080p60.mp4`) and HEVC Main at 6 Mb/s (`/tmp/test-1080p60-hevc.mp4`, x265 with B-frames).
CPU% = (utime + stime) / wall time, where 100% = one core and 800% = the whole SoC.

| Decode | Decoder | FPS | Wall | CPU time | CPU% |
|---|---|---:|---:|---:|---:|
| H.264 1080p60 | software (`h264`, 8 threads) | 295 | 2.04 s | 10.29 s | **506%** |
| H.264 1080p60 | Venus `h264_v4l2m2m` | 100 | 6.01 s | 0.53 s | **8.8%** |
| HEVC 1080p60 | software (`hevc`, 8 threads) | 156 | 3.85 s | 18.48 s | **480%** |
| HEVC 1080p60 | Venus `hevc_v4l2m2m` (590 frames) | 65 | 9.04 s | 0.80 s | **8.8%** |
| H.264 1080p60 | GStreamer `v4l2h264dec` | 97 | 6.19 s | 4.91 s | 79% (includes fakesink copies) |
| HEVC 1080p60 | GStreamer `v4l2h265dec` | 64 | 9.43 s | 6.62 s | 70% |

Findings:
- Venus decodes H.264 1080p at about 100 fps (1.67x real time for 60 fps) and HEVC 1080p at about 65 fps. That is enough for 1080p60, and the CPU stays almost idle.
- Software decode is faster in raw throughput (8 Cortex-A73/A53 cores), but it uses 5 cores. For playback, Venus is the right choice.
- **`hevc_v4l2m2m` in ffmpeg 7.1 hangs at end of stream.** Every frame decodes (590/600 in 9 s), then the drain never finishes, and ffmpeg ignores SIGTERM. Use `-frames:v N` or `timeout -k`. The kernel logs nothing for this. GStreamer `v4l2h265dec` drains cleanly, and mpv also reaches EOF (with a ~3 s delay). So this is an ffmpeg CLI drain problem, not a Venus fault.
- **Kernel log is clean.** `journalctl -k -b | grep -i venus` shows only the two boot lines (non-legacy binding; encoder left off). Benchmarks, mpv runs and GStreamer runs added no venus/v4l2 errors. (`dmesg` alone is not reliable here: sudo audit messages push older lines out of the ring buffer quickly.)
- GStreamer: `gst-inspect-1.0 video4linux2` lists `v4l2h264dec` and `v4l2h265dec` (gst-plugins-good 1.26.2). There is no stateless `v4l2sl*` decoder, as expected, because Venus is a stateful M2M decoder.

## 2. mpv on Wayland: hwdec mode

Each run plays the 10 s clip fullscreen on labwc, with `--vo=gpu --gpu-context=wayland` and no config. Drops were read from mpv's `frame-drop-count` at t = 9 s.

| Clip | hwdec | Result | CPU% (1 core) | Dropped frames at 9 s |
|---|---|---|---:|---:|
| H.264 1080p60 | `no` | software | 156% | 250 |
| H.264 1080p60 | **`v4l2m2m-copy`** | "Using hardware decoding (v4l2m2m-copy)", nv12 | **41.7%** | 388 |
| H.264 1080p60 | `v4l2m2m` | **"Unsupported hwdec: v4l2m2m"**, falls back to software | 155% | — |
| HEVC 1080p60 | `no` | software | 230% | 249 |
| HEVC 1080p60 | `v4l2m2m-copy` | hardware, nv12 | 43.5% | 298 |
| H.264 1080p30 | `v4l2m2m-copy` | hardware | **74.8%** (≈ 9% of the SoC) | **3–5** (clean) |
| H.264 720p60 | `v4l2m2m-copy` | hardware | 62% | 250 |
| YouTube 720p60 avc1 (fmt 298+140) | `v4l2m2m-copy` via `gta4l-play` | hardware, 20 s from 0:30 | 71% (includes yt-dlp startup) | 29 |
| YouTube 480p30 avc1 | `v4l2m2m-copy` | hardware | 47% (includes yt-dlp startup) | 0 |

**Verified mode: `hwdec=v4l2m2m-copy`.** mpv 0.40 offers only the `-copy` variant for V4L2 M2M decoders, so plain `v4l2m2m` is not an option. No green frames, crashes or kernel errors appeared in any run.

### The 60 fps limit is the display path, not the decoder
- With `--video-sync=display-resample`, mpv measured an **estimated display FPS of 41.3**, although the output reports 60 Hz. GPU devfreq goes to its maximum of 950 MHz (governor `simple_ondemand`) as soon as playback starts.
- 1080p60 and 720p60 drop about the same number of frames. Lighter mpv rendering made no difference: `--profile=fast`, `--gpu-dumb-mode=yes` and `--fbo-format=rgba8` each gave about 395 drops. So the limit is the compositor: labwc gles2 has to rotate (transform 90) and scale (1.5) a full-screen 60 fps surface on the Adreno 610.
- `--vo=dmabuf-wayland` fails ("hwupload: failed to upload frame") for both software and `-copy` frames. `--vo=wlshm` uses 259% CPU and still drops frames. `--vo=gpu-next` behaves the same as `gpu`.
- `mesa_glthread=true` changed nothing (74.7% vs 74.9% CPU, same drops), so **`MESA_GLTHREAD` is not added**.
- Practical result: **30 fps content plays cleanly**. Real 60 fps YouTube content at 720p dropped only about 3% (29 frames in 9 s), and is acceptable. The synthetic `testsrc2` clip is a worst case. The `ytdl-format` below therefore prefers 720p–1080p at ≤ 30 fps. A possible future gain outside Track B's scope is avoiding the transform-90 composite (for example, a 0° rotation for video, or hardware plane rotation in the DPU).

## 3. Production files

| Repo file | Live path(s) |
|---|---|
| `overlay-labwc/etc/skel/.config/mpv/mpv.conf` (new) | `/etc/skel/.config/mpv/mpv.conf`, `/home/debian/.config/mpv/mpv.conf` |
| `overlay-labwc/usr/local/bin/gta4l-play` (new, **needs mode 0755**; installed live with `install -m 0755`) | `/usr/local/bin/gta4l-play` |
| `overlay-labwc/etc/skel/.config/labwc/environment` (2 lines appended) | `/etc/skel/.config/labwc/environment`, `/home/debian/.config/labwc/environment` (takes effect at the next labwc login; labwc was **not** restarted) |
| `overlay-labwc/etc/firefox-esr/90-gta4l.js` (prefs added) | `/etc/firefox-esr/90-gta4l.js` |

Note for the coordinator: the existing `usr/local/bin/gta4l-*` scripts are tracked as `100644`, and `core.fileMode=false`. If the image build copies the overlay without a `chmod`, run `git update-index --chmod=+x debian-gta4l/overlay-labwc/usr/local/bin/gta4l-play` when committing.

### mpv.conf highlights
`hwdec=v4l2m2m-copy`, `hwdec-codecs=h264,hevc`, `vo=gpu`, `gpu-context=wayland`, bilinear scale/dscale/cscale with dither, deband, sigmoid and interpolation off, `ao=pipewire`, `fullscreen`, `keep-open`, `osc=yes` with a 2x bottom-bar OSC and `input-touch-emulate-mouse`, a RAM-only demuxer cache (64 MiB forward / 16 MiB back), and:

```
ytdl-format=bestvideo[vcodec^=avc1][height>=720][height<=1080][fps<=30]+bestaudio[acodec^=mp4a]
           /bestvideo[vcodec^=avc1][height<=720]+bestaudio[acodec^=mp4a]
           /bestvideo[vcodec^=avc1][height<=1080]+bestaudio/best[vcodec^=avc1][height<=1080]
           /bestvideo[height<=1080]+bestaudio/best
```
For a video that is only available at 60 fps, this resolves to `298+140` (720p60 avc1 + m4a). The first version of the selector (`[fps<=30]` without `[height>=720]`) dropped such a video to 480p, so the selector was fixed.

### `gta4l-play` usage
```sh
gta4l-play https://www.youtube.com/watch?v=...   # URL (yt-dlp, H.264 on Venus)
gta4l-play ~/Videos/movie.mp4                    # local file (file:// URIs also accepted)
gta4l-play                                       # no argument: plays the URL/path on the Wayland clipboard (wl-paste)
gta4l-play --keep-open=no                        # options only: still reads the clipboard
gta4l-play --60 URL                              # don't prefer <=30 fps streams
gta4l-play URL --start=1:00 --volume=50          # extra args are passed to mpv
GTA4L_YTDLP=/path/to/yt-dlp gta4l-play URL       # force a specific yt-dlp
```
The script forces `--hwdec=v4l2m2m-copy --hwdec-codecs=h264,hevc --vo=gpu --gpu-context=wayland` and the avc1 `ytdl-format`, so it works even with a missing or old `mpv.conf`. Errors are shown with `notify-send` when it is available.
Verified: playback from the clipboard (`wl-copy` → `gta4l-play`) uses Venus, and YouTube plays through Venus with pipewire audio.

**yt-dlp caveat (needs action):** Debian's `yt-dlp 2025.04.30-1` fails on YouTube ("The page needs to be reloaded"). The upstream build `2026.12.06` (`yt-dlp_linux_aarch64`, tested from `/tmp/ytdlp-test/yt-dlp`) works. `gta4l-play` automatically uses `$GTA4L_YTDLP`, `~/.local/bin/yt-dlp` or `/usr/local/bin/yt-dlp` if one exists (through `ytdl_hook-ytdl_path`). Installing upstream yt-dlp permanently is outside Track B's write scope. Recommended (coordinator/user decision):
```sh
mkdir -p ~/.local/bin && curl -fsSL -o ~/.local/bin/yt-dlp \
  https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux_aarch64 && chmod +x ~/.local/bin/yt-dlp
```

## 4. Mesa / Vulkan

| API | Result |
|---|---|
| EGL/OpenGL (`eglinfo -B -p wayland`) | renderer **FD610**, OpenGL 4.6 Core / Mesa 25.0.7 (not llvmpipe) |
| Firefox WebGL | `freedreno -- FD610`, OpenGL ES 3.2 |
| Vulkan (`vulkaninfo --summary`) | GPU0 **Turnip Adreno (TM) 610**, **apiVersion 1.0.305** (A610 has no Vulkan 1.1+ in Turnip), conformance 1.2.7.1. **GPU1 is `llvmpipe` (CPU)** from `lvp_icd.json` |
| Vulkan with `VK_DRIVER_FILES=/usr/share/vulkan/icd.d/freedreno_icd.json` | only Turnip is listed |

Added to `labwc/environment`. All existing lines (`LANG`, `WLR_RENDERER=gles2`, `QT_QPA_PLATFORM`, `MOZ_ENABLE_WAYLAND`, `XMODIFIERS`, `QT_IM_MODULE`, `GTK_IM_MODULE`, `XDG_CURRENT_DESKTOP`) are kept unchanged.
```
MESA_SHADER_CACHE_MAX_SIZE=512M
VK_DRIVER_FILES=/usr/share/vulkan/icd.d/freedreno_icd.json
```
The shader cache is currently about 2 MB (`~/.cache/mesa_shader_cache_db`). The 512M cap only limits eMMC growth. `MESA_GLTHREAD` was **not** added: it gave no measured gain, and enabling it would also affect labwc itself, which could not be restarted for testing.

## 5. Firefox ESR (`/etc/firefox-esr/90-gta4l.js`)

Kept: `media.av1.enabled=false`, `media.mediasource.vp9.enabled=false`, `gfx.webrender.all`, `layers.acceleration.force-enabled`, `apz.overscroll.enabled`, `dom.ipc.processCount=2`, `browser.tabs.unloadOnLowMemory`.
Added:
- Touch: `apz.gtk.kinetic_scroll.enabled=true`, `general.smoothScroll=true`, `dom.w3c_touch_events.enabled=1`
- eMMC/RAM: `browser.cache.disk.smart_size.enabled=false` + `browser.cache.disk.capacity=262144` (256 MiB cap), `browser.cache.memory.capacity=65536` (64 MiB), `browser.sessionstore.interval=60000` (session writes every 60 s instead of 15 s), `media.memory_cache_max_size=65536`

Verification: Firefox 153.8.0esr was launched three times on the live Wayland session with a throwaway profile (`/tmp/ff-trackb-profile`). There were no crashes and no minidumps. `about:support` shows **Compositing: WebRender**, window DPR 1.5, async pan/zoom with touch input enabled, and WebGL on `freedreno -- FD610`. The only stderr output is Firefox's usual WebGL probe message `GL_EXT_shader_texture_lod unsupported`, which is harmless.
Firefox has no V4L2-M2M video decode path for this device, so YouTube in Firefox still uses software H.264. For battery and CPU, `gta4l-play` with Venus is the better way to watch video.

## 6. Leftover temporary files (tmpfs `/tmp`, cleared at reboot, not deleted per policy)

`/tmp/test-1080p60.mp4`, `/tmp/test-1080p60-hevc.mp4`, `/tmp/test-1080p30.mp4`, `/tmp/test-720p60.mp4`, `/tmp/mpvbench.sh`, `/tmp/drops.lua`, `/tmp/mpvb.log`, `/tmp/gp1.log`, `/tmp/gp1.err`, `/tmp/gp2.log`, `/tmp/o.txt`, `/tmp/wlc.log`, `/tmp/ff.log`, `/tmp/ff2.log`, `/tmp/ff3.log`, `/tmp/ff-support.png`, `/tmp/ff-gfx.png`, `/tmp/ff-cfg.png`, `/tmp/ff-trackb-profile/`, `/tmp/ytdlp-test/yt-dlp`, `/tmp/ff-head.js`, `/tmp/env-head`, `/tmp/mpv.conf`, `/tmp/gta4l-play`, `/tmp/environment`, `/tmp/90-gta4l.js`.
Nothing persistent needs cleanup. The new packages (`ffmpeg`, `yt-dlp`, `gstreamer1.0-tools` and their dependencies) are intentional.

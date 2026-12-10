# SM-T500 performance profiles

Live audit on 2026-12-06 KST on Debian 13 arm64 and Linux `7.2.0-debian-gta4l`.
The tablet's persistent profile is `balanced` in `/etc/default/gta4l-perf`.

## Profiles

| Profile | CPU governor | LITTLE/BIG maximum (kHz) | schedutil rate limit | GPU minimum/maximum (MHz) | GPU polling |
| --- | --- | --- | --- | --- | --- |
| balanced | schedutil | 1,804,800 / 2,016,000 | 500 µs | 465 / 950 | 20 ms |
| performance | performance | 1,804,800 / 2,016,000 | — | 745 / 950 | 20 ms |
| powersave | schedutil | 1,305,600 / 1,401,600 | 2,000 µs | 320 / 600 | 50 ms |

All three profiles use a 300,000 kHz CPU policy floor and GPU `simple_ondemand`.
The CPU `performance` governor requests the maximum permitted frequency.
`performance` entry requires an active guard and a maximum SoC reading below
70°C. The service checks every 0.5 s while either policy uses the performance
governor and applies `powersave` at 77°C or if all SoC readings become
unavailable. It samples the CPU governors every 2 s outside performance mode.
The fallback persists until another profile is selected or the configured boot
profile is reapplied. Kernel thermal policy and trip points stay under kernel
control. The guard is a sampled fallback, so the measured peaks below describe
these test runs and may differ under other loads and ambient conditions.

The service is wanted by `multi-user.target` and ordered after it.
`DefaultDependencies=no` avoids an implicit reverse ordering dependency.
Shutdown ordering and conflict are explicit. The service first applies the boot
profile and then runs the guard. To change the current profile independently of
the boot default, invoke `sudo gta4l-perf balanced`, `sudo gta4l-perf
performance`, or `sudo gta4l-perf powersave`. Anyone can read `gta4l-perf status`.

## Live sysfs audit

- `policy0` controls CPUs 0–3 with the 300,000–1,804,800 kHz table. Its OPPs
  are 300000, 614400, 864000, 1017600, 1305600, 1420800, 1612800 and 1804800 kHz.
  `policy4` controls CPUs 4–7 at 300000, 652800, 902400, 1056000, 1401600,
  1536000, 1612800, 1804800 and 2016000 kHz. Both exposed `conservative`,
  `ondemand`, `userspace`, `powersave`, `performance`, and `schedutil`.
  The starting governor, CPU bounds and writable `schedutil/rate_limit_us`
  were `schedutil`, 300,000 kHz to the full clock, and 1,000 µs on both policies.
  Both policy boost flags read `0` and their boost frequency lists were empty.
- `5900000.gpu` exposed `userspace`, `simple_ondemand`, and the
  320/465/600/745/820/900/950 MHz OPPs. The baseline was `simple_ondemand`
  at 320–950 MHz with a 50 ms polling interval and a delayed timer.
  `polling_interval` accepted 20 ms. The governor exposed no
  `simple_ondemand` threshold files.
- All 18 thermal zones reported `step_wise`. CPU zones 6–12 exposed
  passive 90/95°C and critical 110°C trips. GPU zone 15 exposed passive 85°C
  and critical 110°C trips. Zones 0–5 and 13–14 exposed passive 115/125°C
  trips. The PMI632 and PM6125 PMIC sensors exposed passive 95°C and hot
  115°C trips, with critical limits of 125°C and 145°C respectively. Max
  SoC readings exclude the two PMIC sensors. The exposed cooling devices
  were `devfreq-5900000.gpu` (states 0–6) and `ath10k_thermal` (0–100).

## IRQ routing

The script resolves Linux IRQ numbers from action names in `/proc/interrupts`.
It writes `smp_affinity_list` only for the matching GICv3 IRQs, then reads
`effective_affinity_list` to confirm the controller applied each CPU.

| Action | Observed IRQ | Effective CPU before → after |
| --- | --- | --- |
| Wi-Fi CE0 … CE11 | 146, 149, 152, 153, 155, 160–166 | 0 each → 1, 1, 2, 3, 1, 2, 3, 1, 2, 3, 1, 2 |
| GPU `gpu-irq` | 122 | 0 → 2 |
| eMMC `mmc0` | 123 | 0 → 3 |
| Touch transport `4a80000.spi` | 115 | 0 → 3 |
| Venus `venus` | 140 | 0 → 2 |
| MDSS `msm` / `dsi_isr` | 120 / 121 | Chained children with read-only affinity and no effective list |
| Touch GPIO `spi0.0` | 129 | No effective list. The GPIO driver delegates affinity only to directly routed wake IRQs |

The display interrupt behind MDSS is chained. The shared GPIO routing also
carries lines unrelated to touch. The script leaves these parent routes alone.
The 16 GICv3 affinity writes succeeded. CPU 0 and the big cluster receive
none of those selected GICv3 IRQs after tuning.

The post-test counters showed 7,486 GPU IRQs on CPU 2, 1,778 eMMC IRQs on
CPU 3, 2,461 Wi-Fi CE1 IRQs on CPU 1, and 2,884 Wi-Fi CE2 IRQs on CPU 2.
Those counters were all zero on the destination CPUs before applying the
profiles. SPI and Venus were idle in the post-apply capture, so their routing
was verified through effective affinity.

## Measurement results

The workload began from different idle temperatures, and the other tracks
continued to share the device. Figures are individual live runs, with rounded
storage units of 1 MB = 1,000,000 bytes.

| CPU workload | Before (MB/s) | Balanced (MB/s) | Performance (MB/s) |
| --- | ---: | ---: | ---: |
| OpenSSL SHA-256, continuous on CPU 6 | 1,007.659 | 1,016.248 | 1,016.327 |
| Python SHA-256, 45% duty cycle on CPU 6 | 410.895 | 314.861 | 417.007 |
| Python SHA-256, 45% duty cycle on CPUs 0–7 | 2,542.814 | 2,556.574 | 2,705.416 |
| OpenSSL SHA-256, continuous on CPUs 0–7 | 79.3°C test cutoff | 79.0°C test cutoff | 5,388.889, including guard fallback |

Balanced CPU 6 took 16.12 µs per 16 KiB OpenSSL block on average, compared
with 16.26 µs before tuning. Balanced changed continuous single-core
throughput by +0.85%, duty-cycled single-core throughput by −23.4%, and
duty-cycled eight-core throughput by +0.54%. Performance improved duty-cycle
throughput by +1.49% on CPU 6 and +6.39% across all cores versus baseline.
The baseline and balanced runs observed the same peak CPU clocks. A
second balanced duty-cycle run on CPU 6 reached 335.864 MB/s, 18.3% below
baseline, with a 47.5°C peak. The comparison includes differences in
starting temperature and shared workload.

| Thermal workload | Before max SoC (°C) | Balanced max SoC (°C) | Performance max SoC (°C) |
| --- | ---: | ---: | ---: |
| OpenSSL on CPU 6, 15 s | 72.1 | 54.6 | 58.1 |
| Duty cycle on CPU 6, 15 s | 56.8 | 45.0 | 53.1 |
| Duty cycle on CPUs 0–7, 15 s | 66.5 | 62.5 | 66.5 |
| OpenSSL on CPUs 0–7, up to 15 s | 79.3 | 79.0 | 78.4 |

The 15 s performance-mode OpenSSL run completed with a 78.1°C peak in
the benchmark sampler. The service logged 78.4°C and applied powersave at
19:58:40 KST. The reported throughput includes that transition. The test
shows that the performance profile can exceed 65°C under continuous
eight-core CPU load. Balanced remains the persistent default.

| GPU render, 15 s | Before | Balanced | Performance | Powersave |
| --- | ---: | ---: | ---: | ---: |
| Idle clock (MHz) | 320 | 465 | 745 | 320 |
| First observed configured maximum (ms after submission began) | 74 to 950 MHz | 33 to 950 MHz | 33 to 950 MHz | 42 to 600 MHz |
| Completed frames | 1,322 | 1,298 | 1,530 | 915 |
| Peak SoC and GPU temperature (°C) | 57.1 | 55.3 | 59.0 | 47.8 |
| Clock at first recovery sample, ~100 ms after load (MHz) | 600 | 465 | 745 | 320 |

The GPU times include the first render and readback and depend on the
per-frame sampling cadence. The shorter first observed ramp in balanced
mode came with 1.9% lower measured frame throughput in this run.

## Final verification

All three profiles were applied over SSH. The tablet returned to
`balanced` at 19:59 KST. The final check at 20:00 KST read 41.5°C and
500 µs from both schedutil tunables. The service was active and enabled.
`NetworkManager`, `greetd` and Docker were active.
The Docker client reported server version `26.1.5+dfsg1` while powersave
was active. Wi-Fi retained `<TABLET_IP>/24`, `/dev/input/event3`
identified the Himax HX83102E Touchscreen, and `labwc`,
`gta4l-touch-gestures` and `wvkbd-gta4l` processes were present.
Service start and restart verified application of the persistent setting.
Both deployed file hashes matched the repository copies. The script passed
`sh -n` and the unit passed `systemd-analyze verify`.

## Commands

Run the device-side commands in Bash from an SSH session opened with
`ssh -o BatchMode=yes -o StrictHostKeyChecking=no debian@<TABLET_IP>`.

```sh
for d in /sys/devices/system/cpu/cpufreq/policy{0,4} /sys/class/devfreq/5900000.gpu; do
    ls -lL "$d"
    for f in "$d"/{affected_cpus,related_cpus,cpuinfo_min_freq,cpuinfo_max_freq,scaling_available_frequencies,scaling_available_governors,scaling_governor,scaling_cur_freq,scaling_min_freq,scaling_max_freq,available_governors,available_frequencies,governor,cur_freq,min_freq,max_freq,polling_interval,timer} "$d"/schedutil/* "$d"/simple_ondemand/*; do
        if [ -f "$f" ]; then printf '%s: ' "$f"; cat "$f"; fi
    done
done
for z in /sys/class/thermal/thermal_zone*; do
    cat "$z/type" "$z/temp" "$z/policy" "$z"/trip_point_*
done
cat /proc/interrupts
for n in 115 120 121 122 123 129 140 146 149 152 153 155 160 161 162 163 164 165 166; do
    cat "/proc/irq/$n"/{smp_affinity,smp_affinity_list,effective_affinity_list}
done

sudo /bin/sh -n /usr/local/bin/gta4l-perf
sudo systemd-analyze verify /etc/systemd/system/gta4l-perf.service
sudo systemctl daemon-reload
sudo systemctl enable --now gta4l-perf.service
systemctl is-enabled gta4l-perf.service
systemctl is-active gta4l-perf.service
systemctl show -p After multi-user.target gta4l-perf.service
sudo gta4l-perf balanced
sudo gta4l-perf performance
sudo gta4l-perf powersave
sudo gta4l-perf balanced
gta4l-perf status
sudo journalctl -u gta4l-perf.service --no-pager

taskset -c 6 openssl speed -elapsed -seconds 15 -bytes 16384 -evp sha256
taskset -c 0-7 openssl speed -elapsed -seconds 15 -bytes 16384 -multi 8 -evp sha256
```

The OpenSSL commands were run under a wrapper that sampled sysfs and stopped
the load at 79°C. For a stable eight-core comparison the duty-cycled test
used standard-library Python and pinned one SHA-256 worker to each selected
CPU. The GPU test used Mesa EGL's surfaceless platform and verified the FD610
renderer before submitting a 1,024 × 1,024 fragment workload. Pulse tests ran
for 15 seconds and sampled SoC temperatures. The other tuning tracks and
desktop remained live during measurements.

The tablet was kept online through verification. `systemctl list-unit-files`
showed both the live state and preset as `enabled`. The unit invokes the script
through `/bin/sh` because the image builder currently applies mode 0644 to
overlay files under `usr/local/bin`. The direct CLI needs mode 0755 on a newly
built image. The live script has mode 0755.

## Reproduction scripts

Run each block inside the same SSH session before changing the profile, and
repeat after selecting a profile. The CPU and GPU loads ran separately.

### CPU duty-cycled SHA-256

```sh
python3 -u - <<'PY'
import hashlib, multiprocessing as mp, os, statistics, time
from pathlib import Path

zones = {z: (z/"type").read_text().strip() for z in Path("/sys/class/thermal").glob("thermal_zone*")}
zones = {z:n for z,n in zones.items() if not n.startswith(("pmi632", "pm6125"))}
freqs = [Path("/sys/devices/system/cpu/cpufreq")/p/"scaling_cur_freq" for p in ("policy0","policy4")]
freqs.append(Path("/sys/class/devfreq/5900000.gpu/cur_freq"))
def temperatures():
    readings = {n:int((z/"temp").read_text()) for z,n in zones.items()}
    return max(readings.values()), readings["gpu-thermal"]

def worker(cpu, start, output):
    os.sched_setaffinity(0,{cpu})
    data = bytes(16384)
    count = 0
    for step in range(150):
        begin = start + step*.10
        time.sleep(max(0,begin-time.monotonic()))
        end = begin + .045
        while time.monotonic() < end:
            hashlib.sha256(data).digest()
            count += 1
    output.send(count)
    output.close()

for cpus in ([6], list(range(8))):
    cooldown = time.monotonic()+45
    while temperatures()[0] > 60000 and time.monotonic() < cooldown:
        time.sleep(.25)
    initial = temperatures()
    start = time.monotonic()+.65
    channels = [mp.Pipe(False) for cpu in cpus]
    procs = [mp.Process(target=worker,args=(cpu,start,pair[1])) for cpu,pair in zip(cpus,channels)]
    for proc in procs:
        proc.start()
    peak, peakfreq, stopped = initial, [0,0,0], False
    while any(proc.is_alive() for proc in procs):
        peak = tuple(map(max,zip(peak,temperatures())))
        peakfreq = list(map(max,zip(peakfreq,(int(p.read_text()) for p in freqs))))
        if peak[0] >= 79000:
            for proc in procs:
                if proc.is_alive(): proc.terminate()
            stopped = True
            break
        time.sleep(.10)
    for proc in procs:
        proc.join()
    if stopped:
        print("thermal cutoff",cpus,initial,peak,flush=True)
    else:
        counts = [pair[0].recv() for pair in channels]
        print("CPUs",cpus,"blocks",counts,"MB/s",round(sum(counts)*16384/(15*1e6),3),
              "start",initial,"peak",peak,"end",temperatures(),"freq_peaks",peakfreq,flush=True)
    time.sleep(4)
PY
```

### GPU render and devfreq sampling

```sh
python3 -u - <<'PY'
import ctypes as c
import os, time
from pathlib import Path

os.environ.setdefault("EGL_PLATFORM", "surfaceless")
egl = c.CDLL("libEGL.so.1")
gl = c.CDLL("libGLESv2.so.2")
ptr, integer = c.c_void_p, c.c_int
def bind(lib, name, result, *args):
    fn = getattr(lib, name)
    fn.restype, fn.argtypes = result, args
    return fn
def attrs(*values):
    return (integer * (len(values) + 1))(*values, 0x3038)

dpy = bind(egl, "eglGetDisplay", ptr, ptr)(None)
assert bind(egl, "eglInitialize", integer, ptr, ptr, ptr)(dpy, None, None)
assert bind(egl, "eglBindAPI", integer, integer)(0x30A0)
cfg, n = ptr(), integer()
assert bind(egl, "eglChooseConfig", integer, ptr, ptr, ptr, integer, ptr)(dpy, attrs(0x3033, 1, 0x3040, 4, 0x3024, 8), c.byref(cfg), 1, c.byref(n)) and n.value
size = 1024
surf = bind(egl, "eglCreatePbufferSurface", ptr, ptr, ptr, ptr)(dpy, cfg, attrs(0x3057, size, 0x3056, size))
ctx = bind(egl, "eglCreateContext", ptr, ptr, ptr, ptr, ptr)(dpy, cfg, None, attrs(0x3098, 2))
assert surf and ctx and bind(egl, "eglMakeCurrent", integer, ptr, ptr, ptr, ptr)(dpy,surf,surf,ctx)
renderer = bind(gl, "glGetString", c.c_char_p, integer)(0x1F01)
assert b"FD610" in renderer, renderer
create = bind(gl, "glCreateShader", integer, integer)
source = bind(gl, "glShaderSource", None, integer, integer, ptr, ptr)
compile_shader = bind(gl, "glCompileShader", None, integer)
shader_param = bind(gl, "glGetShaderiv", None, integer, integer, ptr)
program = bind(gl, "glCreateProgram", integer)()
attach = bind(gl, "glAttachShader", None, integer, integer)
for kind, code in (
    (0x8B31, b"attribute vec2 vertex; void main() { gl_Position = vec4(vertex, 0., 1.); }"),
    (0x8B30, b"precision highp float; uniform float tick; void main() { vec2 p = gl_FragCoord.xy * .001; float v = p.x + tick; for (int i = 0; i < 24; i++) { v = sin(v * 1.1 + p.y) + cos(v * .8 + p.x); } gl_FragColor = vec4(v, p, 1.); }")):
    shader = create(kind)
    source(shader, 1, c.byref(c.c_char_p(code)), None)
    compile_shader(shader)
    shader_param(shader,0x8B81,c.byref(n))
    assert n.value
    attach(program,shader)
bind(gl,"glLinkProgram",None,integer)(program)
bind(gl,"glGetProgramiv",None,integer,integer,ptr)(program,0x8B82,c.byref(n))
assert n.value
bind(gl,"glUseProgram",None,integer)(program)
pos = bind(gl,"glGetAttribLocation",integer,integer,c.c_char_p)(program,b"vertex")
tick = bind(gl,"glGetUniformLocation",integer,integer,c.c_char_p)(program,b"tick")
assert pos >= 0 and tick >= 0
verts = (c.c_float * 6)(-1,-1,3,-1,-1,3)
bind(gl,"glEnableVertexAttribArray",None,integer)(pos)
bind(gl,"glVertexAttribPointer",None,integer,integer,integer,c.c_ubyte,integer,ptr)(pos,2,0x1406,0,0,verts)
bind(gl,"glViewport",None,integer,integer,integer,integer)(0,0,size,size)
uniform = bind(gl,"glUniform1f",None,integer,c.c_float)
draw = bind(gl,"glDrawArrays",None,integer,integer,integer)
finish = bind(gl,"glFinish",None)
pixel = (c.c_ubyte * 4)()
read = bind(gl,"glReadPixels",None,integer,integer,integer,integer,integer,integer,ptr)
freq = Path("/sys/class/devfreq/5900000.gpu/cur_freq")
zones = {z:(z/"type").read_text().strip() for z in Path("/sys/class/thermal").glob("thermal_zone*")}
zones = {z:n for z,n in zones.items() if not n.startswith(("pmi632","pm6125"))}
def temps():
    readings = {n:int((z/"temp").read_text()) for z,n in zones.items()}
    return max(readings.values()), readings["gpu-thermal"]
def frequency(): return int(freq.read_text())

print(renderer.decode(), "idle", frequency(), "start", temps(), flush=True)
start = time.monotonic()
frames, peak, previous, last_temp_at = 0, temps(), None, 0
while time.monotonic()-start < 15:
    uniform(tick,frames*.001)
    draw(4,0,3)
    read(size//2,size//2,1,1,0x1908,0x1401,pixel)
    finish()
    frames += 1
    elapsed = time.monotonic()-start
    current = frequency()
    if current != previous:
        print(f"{elapsed:.3f}s {current}",flush=True)
        previous=current
    if elapsed-last_temp_at >= .10:
        peak=tuple(map(max,zip(peak,temps())))
        last_temp_at=elapsed
        if peak[0] >= 79000:
            print("thermal cutoff",peak,flush=True)
            break
print("frames",frames,"elapsed",round(time.monotonic()-start,3),"peak",peak,"last",list(pixel),flush=True)
for delay in (0.10, 0.40, 0.50):
    time.sleep(delay)
    print("recovery",round(time.monotonic()-start,3),frequency(),temps(),flush=True)
PY
```

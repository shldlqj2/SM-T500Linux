# SM-T500 (`gta4lwifi`) Native Debian 13 (Trixie, `arm64`) Port

Samsung Galaxy Tab A7 10.4 (2020) Wi-Fi (`SM-T500`, Snapdragon 662 / SM6115, `soc_id=444`, 3GB LPDDR4X, 32GB eMMC, `hx83102e_lide_hsd_video` panel)에 **네이티브 Debian 13 (Trixie, `arm64`) + Linux `7.2.0-debian-gta4l` + Labwc (Wayland) + Docker Engine**을 포팅·검증한 프로젝트입니다.

- **부팅 체인**: `Samsung ABL` → `U-Boot (u-boot-gta4l)` → `FIT (Linux 7.2.0-debian-gta4l + initramfs + sm6115-samsung-gta4l.dtb)` → **`PID 1 = Debian systemd (/sbin/init)`**
- **주요 패치**: `himax-hx83102e-spi` 1 KiB 헤더 펌웨어(`Himax_firmware_lide_hsd.bin`) 파싱 수정 ([0001-Input-himax-hx83102e-spi-support-1K-header-firmware-.patch](debian-gta4l/kernel/patches/0001-Input-himax-hx83102e-spi-support-1K-header-firmware-.patch))

---

## 1. 실기기 검증 현황

| 기능 | 상태 | 실측 결과 |
|---|:---:|---|
| 네이티브 Debian 13 / `PID 1` | ✅ | Debian 13.8 (Trixie `arm64`), `7.2.0-debian-gta4l`, `systemd 257`, 실패 유닛 `0` |
| 디스플레이 (`hx83102e_lide_hsd_video`) | ✅ | `DSI-1` `2000×1200` 가로 (`Transform: 270`, `Scale: 1.5`), 밝기 최소 바닥 `45/4095` 적용 |
| 터치스크린 (`Himax HX83102E`) | ✅ | 1K 헤더 패치 적용, chip ID `00 2e 10 83`, FW `8403`/`0d06` (193ms), 180° 보정 적용 |
| GPU 하드웨어 가속 (Adreno 610) | ✅ | OpenGL 4.6 / GLES 3.2 (`freedreno FD610`), Vulkan (`Turnip Adreno 610`, Mesa 25.0.7) |
| Labwc Wayland 데스크톱 | ✅ | `greetd` (`tuigreet` on `tty1`) + `labwc` + `waybar` + `foot` + `wvkbd` + `fonts-noto-cjk` |
| 메모리 / 스토리지 최적화 | ✅ | GUI+Docker+FastRPC 실행 시 **491 MiB 사용 / 2.1 GiB 가용** + ZRAM `2.0 GiB (zstd)` + MGLRU + eMMC `bfq`, 루트 `20 GiB` 여유 |
| 네이티브 Docker (`arm64`) | ✅ | `docker.io 26.1.5` (`overlay2`, cgroup v2, AppArmor/seccomp), `hello-world (arm64v8)` 통과, 로그 `10m×3` 제한 |
| 하드웨어 영상 디코딩 (Venus) | ✅ | `/dev/video0` V4L2 M2M `H264`, `HEVC` (`NV12`, `Q08C`) |
| Wi-Fi / Bluetooth | ✅ | WCN3990 5GHz (`wlan0`), Bluetooth `hci0` (`gta4l-bootmac`) |
| 오디오 (스피커 / 마이크) | ✅ | PipeWire 1.4.2 + WirePlumber 0.5.8 + ALSA UCM2 `HiFi` (`S16LE`, 48kHz, FS1818U 4앰프) |
| 배터리 / 충전 | ✅ | `qcom-qg-battery` (7040mAh), PMI632 충전 워치독 20초 주기, 실시간 `Charging` 확인, U-Boot 오프라인 충전 |
| ADSP FastRPC (`hexagonrpcd-gta4l`) | ✅ | `rootpd` + `sensorspd` (SoC 444 레지스트리) 기동, ADSP/ALSA 크래시 없음 (`libssc`/`iio-sensor-proxy`는 선택 Phase 5B) |
| 알려진 하드웨어 제약 | ⚠️/❌ | 헤드폰 우측 채널 미출력, USB OTG+동시충전 불가(PMI632 PD 미지원), 카메라/GPS/VP9·인코딩 미지원 |

상세 리포트 및 가이드:
- [SM-T500 네이티브 Debian 13 자력 포팅 학습 가이드](DEBIAN_PORTING_STUDY_GUIDE.md)
- [커널 감사 및 최적화 리포트](debian-gta4l/kernel/optimization-report.md)
- [Debian 13 Trixie 패키지 검증](debian-gta4l/packages-trixie.md)
- [Phase 5 실기기 검증 리포트](debian-gta4l/phase5-verification-report.md)

---

## 2. 일상 운영 치트시트

### 보안 (최초 1회 권장)
초기 계정(`debian` / `root`) 비밀번호가 `debian`이므로 비밀번호를 변경하세요:
```sh
passwd
sudo passwd root
```

### SSH 및 공유기 고정 DHCP
- SSH 접속: `ssh debian@<TABLET_IP>`
- 공유기 DHCP 고정 할당용 `wlan0` MAC: 기기에서 `ip link show wlan0`으로 확인 (부팅마다 `gta4l-bootmac`가 시리얼 해시 기반 고정 로컬 MAC `02:...` 부여)
- 비상 USB 네트워크: `/etc/default/gta4l-usb-gadget`가 Windows 11 내장 드라이버용 **`GTA4L_USB_PROTOCOL=ncm`**으로 설정됨 (`172.16.42.1/24`)

### GUI / 헤드리스 Docker 모드 전환
```sh
# GUI 끄기 (Docker/서버용 RAM ~2.4 GiB 확보)
sudo systemctl stop greetd

# GUI 다시 켜기
sudo systemctl start greetd
```

### 배터리 및 시스템 상태 확인
```sh
cat /sys/class/power_supply/qcom-qg-battery/capacity
cat /sys/class/power_supply/qcom-qg-battery/status
free -h && swapon --show
docker ps -a
```

---

## 3. 커널 / 부트 이미지 업데이트 절차

WSL2 (`<wsl-distro>`, 예: Ubuntu 22.04)에서 재빌드 후 U-Boot `fastboot`로 **약 3초** 만에 업데이트할 수 있습니다:
```bash
# 1. WSL2에서 커널 재빌드
wsl -d <wsl-distro> -u root -- bash debian-gta4l/scripts/build-kernel.sh

# 2. boot.img 재생성 (Image.gz + initrd + DTB + U-Boot)
python3 debian-gta4l/scripts/build-bootimg.py \
  --kernel debian-gta4l/out/kernel/Image.gz \
  --initramfs debian-gta4l/out/images/initrd.img-7.2.0-debian-gta4l \
  --dtb debian-gta4l/out/kernel/sm6115-samsung-gta4l.dtb \
  --uboot debian-gta4l/out/uboot/u-boot-nodtb.bin.gz \
  --uboot-dtb debian-gta4l/out/uboot/sm6115-samsung-gta4l.dtb \
  --out debian-gta4l/out/images/boot.img \
  --odin-tar debian-gta4l/out/images/gta4l-debian-boot.tar

# 3. U-Boot 메뉴에서 2. Enter fastboot mode 진입 후 플래싱
fastboot flash boot debian-gta4l/out/images/boot.img
fastboot reboot
```

> **중요**: `boot` 파티션이 커널을 직접 품고 있으므로, 태블릿에서 `apt upgrade` 시 `/boot`의 `initrd` 갱신이 실제 `boot` 파티션을 바꾸지 않습니다. 커널/모듈을 교체할 때는 위 절차로 `boot.img`를 갱신하세요.

---

## 4. 순정 복구 및 빌드 임시 파일

- **전체 순정 Android 12 복구**: Download 모드(`Vol Up + Vol Down + USB`) 진입 → Odin3에서 `OriginalOS/`의 `BL`, `AP`, `CSC` 플래싱
- **임시 빌드 디렉터리**: WSL2 빌드 중간 산출물은 `/root/sm-t500-build`에 생성되므로, 빌드 완료 후 필요에 따라 정리하세요.

---

## 5. 라이선스 및 업스트림 출처 (License & Credits)

- **라이선스**: 본 저장소의 스크립트·오버레이·문서는 **MIT License**로 배포되며, [`debian-gta4l/kernel/patches/`](debian-gta4l/kernel/patches/) 및 커널 설정 파일은 Linux 커널 파생물로서 **GPL-2.0-only**를 따릅니다. 자세한 내용은 [`LICENSE`](LICENSE)를 참고하세요.
- **독점 펌웨어 미포함**: 삼성/퀄컴/Himax/FourSemi 독점 바이너리 펌웨어는 본 저장소에 포함되지 않으며, 사용자가 보유한 기기에서 직접 추출해야 합니다.
- **업스트림 크레딧**:
  - [limonabisi/pmaports-gta4l](https://github.com/limonabisi/pmaports-gta4l) (MIT, `LinuxForGta4l/postmarketos-packages-gta4l` 및 postmarketOS 기반) — ALSA UCM2, WirePlumber, udev/NetworkManager 규칙 및 펌웨어 임포트 구조
  - [limonabisi/linux-gta4l](https://github.com/limonabisi/linux-gta4l) & [LinuxForGta4l/linux](https://github.com/LinuxForGta4l/linux) (GPL-2.0-only) — Linux 7.2 SM6115/`gta4l` 커널 베이스
  - [limonabisi/u-boot-gta4l](https://github.com/limonabisi/u-boot-gta4l) (GPL-2.0+) — SM-T500 U-Boot 체인로더
  - [linux-msm/hexagonrpc](https://github.com/linux-msm/hexagonrpc) — ADSP FastRPC 데몬(`hexagonrpcd`)
  - [jjsullivan5196/wvkbd](https://github.com/jjsullivan5196/wvkbd) (GPL-3.0-only) — 한글 2벌식 화상키보드 빌드 대상
